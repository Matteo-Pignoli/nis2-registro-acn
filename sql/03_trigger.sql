-- =============================================================================
-- Registro NIS2 / ACN - 03_trigger.sql
-- Funzioni di supporto e trigger per:
--   A. regole di dominio (modello di categorizzazione applicabile, categoria pre-assegnata)
--   B. integrità non esprimibile con vincoli dichiarativi (coerenza tra organizzazioni,
--      aciclicità del grafo delle dipendenze, motivazione degli scostamenti)
--   C. versioning dei record (numero di versione, controllo ottimistico della concorrenza)
--   D. storico append-only delle modifiche (audit trail)
--   E. immutabilità dei profili ACN inviati
--
-- Codici di errore applicativi (SQLSTATE personalizzati, classe "NS"):
--   NS001 incoerenza tra organizzazioni      NS006 cambio di organizzazione non ammesso
--   NS002 ciclo nel grafo delle dipendenze   NS007 conflitto di versione (concorrenza)
--   NS003 scostamento senza motivazione      NS008 validazione profilo non superata
--   NS004 profilo non modificabile           NS009 integrità/allineamento profilo
--   NS005 storico append-only
--
-- Ordine di esecuzione: PostgreSQL esegue i trigger dello stesso evento in ordine
-- alfabetico di nome. Si usano quindi i prefissi:
--   trg_c_*  controlli di coerenza (BEFORE)      trg_v_*  versioning (BEFORE)
--   trg_z_*  storico (AFTER)
-- =============================================================================

-- =============================================================================
-- A. FUNZIONI DI DOMINIO
-- =============================================================================

-- Modello di categorizzazione applicabile a un'organizzazione (Determinazione ACN 155238/2026):
--   1) quello del settore principale;
--   2) in assenza del principale, ALL1 se almeno un settore lo prevede, altrimenti ALL2
--      (min() sfrutta l'ordinamento 'ALL1' < 'ALL2');
--   3) in assenza di settori, ALL2 (modello "residuale").
CREATE OR REPLACE FUNCTION nis2.fn_modello_organizzazione(p_organizzazione_id bigint)
RETURNS varchar
LANGUAGE sql
STABLE
AS $$
    SELECT coalesce(
        (SELECT s.modello_codice
           FROM nis2.organizzazione_settore os
           JOIN nis2.settore s ON s.codice = os.settore_codice
          WHERE os.organizzazione_id = p_organizzazione_id
            AND os.principale),
        (SELECT min(s.modello_codice)
           FROM nis2.organizzazione_settore os
           JOIN nis2.settore s ON s.codice = os.settore_codice
          WHERE os.organizzazione_id = p_organizzazione_id),
        'ALL2'
    )::varchar;
$$;
COMMENT ON FUNCTION nis2.fn_modello_organizzazione(bigint)
    IS 'Modello di categorizzazione ACN (ALL1/ALL2) applicabile all''organizzazione, derivato dai settori';

-- Categoria di rilevanza pre-assegnata a una macro-area per una data organizzazione
CREATE OR REPLACE FUNCTION nis2.fn_categoria_predefinita(p_organizzazione_id bigint, p_macro_area varchar)
RETURNS varchar
LANGUAGE sql
STABLE
AS $$
    SELECT cp.categoria_codice
      FROM nis2.categoria_predefinita cp
     WHERE cp.macro_area_codice = p_macro_area
       AND cp.modello_codice = nis2.fn_modello_organizzazione(p_organizzazione_id);
$$;
COMMENT ON FUNCTION nis2.fn_categoria_predefinita(bigint, varchar)
    IS 'Categoria di rilevanza pre-assegnata alla macro-area secondo il modello applicabile all''organizzazione';

-- =============================================================================
-- B. INTEGRITÀ CROSS-TABELLA
-- =============================================================================

-- B.1 Servizio e asset collegati devono appartenere alla stessa organizzazione -------
CREATE OR REPLACE FUNCTION nis2.fn_trg_servizio_asset_coerenza()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_org_servizio bigint;
    v_org_asset    bigint;
BEGIN
    SELECT s.organizzazione_id INTO v_org_servizio FROM nis2.servizio s WHERE s.id = NEW.servizio_id;
    SELECT a.organizzazione_id INTO v_org_asset    FROM nis2.asset    a WHERE a.id = NEW.asset_id;

    -- Riferimenti inesistenti: se ne occupa la FK (errore 23503) al termine dell'istruzione
    IF v_org_servizio IS NULL OR v_org_asset IS NULL THEN
        RETURN NEW;
    END IF;

    IF v_org_servizio <> v_org_asset THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS001',
            MESSAGE = format('Il servizio %s (organizzazione %s) non può essere supportato dall''asset %s (organizzazione %s)',
                             NEW.servizio_id, v_org_servizio, NEW.asset_id, v_org_asset),
            HINT    = 'Servizio e asset devono appartenere alla stessa organizzazione.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_servizio_asset_coerenza
    BEFORE INSERT OR UPDATE OF servizio_id, asset_id ON nis2.servizio_asset
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_servizio_asset_coerenza();

-- B.2 Dipendenze tra asset: stessa organizzazione e grafo aciclico ------------------
CREATE OR REPLACE FUNCTION nis2.fn_trg_dipendenza_asset_coerenza()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_org_dipendente bigint;
    v_org_richiesto  bigint;
    v_ciclo          boolean;
BEGIN
    SELECT a.organizzazione_id INTO v_org_dipendente FROM nis2.asset a WHERE a.id = NEW.asset_id;
    SELECT a.organizzazione_id INTO v_org_richiesto  FROM nis2.asset a WHERE a.id = NEW.asset_richiesto_id;

    IF v_org_dipendente IS NULL OR v_org_richiesto IS NULL THEN
        RETURN NEW;  -- gestito dalla FK
    END IF;

    IF NEW.asset_id = NEW.asset_richiesto_id THEN
        RETURN NEW;  -- autodipendenza: gestita dal CHECK ck_dipasset_no_self (errore 23514)
    END IF;

    IF v_org_dipendente <> v_org_richiesto THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS001',
            MESSAGE = format('Dipendenza non ammessa tra asset di organizzazioni diverse (%s -> %s)',
                             NEW.asset_id, NEW.asset_richiesto_id),
            HINT    = 'Le dipendenze da terze parti si modellano con contratto_fornitura e asset_fornitura.';
    END IF;

    -- Serializza le modifiche al grafo della stessa organizzazione: due transazioni
    -- concorrenti non possono chiudere un ciclo inserendo ciascuna "metà" dell'anello.
    -- (In READ COMMITTED ogni query della funzione vede i dati confermati dopo il lock.)
    PERFORM pg_advisory_xact_lock(v_org_dipendente);

    -- Esiste già un cammino asset_richiesto_id ->* asset_id? Allora il nuovo arco
    -- asset_id -> asset_richiesto_id chiuderebbe un ciclo. UNION (non UNION ALL)
    -- garantisce la terminazione della ricorsione anche in presenza di dati anomali.
    WITH RECURSIVE raggiungibili(id) AS (
        SELECT NEW.asset_richiesto_id
        UNION
        SELECT d.asset_richiesto_id
          FROM nis2.dipendenza_asset d
          JOIN raggiungibili r ON d.asset_id = r.id
         WHERE d.id IS DISTINCT FROM NEW.id   -- in UPDATE si ignora la versione precedente dell'arco
    )
    SELECT EXISTS (SELECT 1 FROM raggiungibili WHERE id = NEW.asset_id) INTO v_ciclo;

    IF v_ciclo THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS002',
            MESSAGE = format('La dipendenza %s -> %s introdurrebbe un ciclo nel grafo degli asset',
                             NEW.asset_id, NEW.asset_richiesto_id),
            HINT    = 'Il grafo delle dipendenze deve essere aciclico (DAG).';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_dipendenza_asset_coerenza
    BEFORE INSERT OR UPDATE OF asset_id, asset_richiesto_id ON nis2.dipendenza_asset
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_dipendenza_asset_coerenza();

-- B.3 Asset e contratto di fornitura della stessa organizzazione ---------------------
CREATE OR REPLACE FUNCTION nis2.fn_trg_asset_fornitura_coerenza()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_org_asset     bigint;
    v_org_contratto bigint;
BEGIN
    SELECT a.organizzazione_id INTO v_org_asset     FROM nis2.asset a               WHERE a.id = NEW.asset_id;
    SELECT c.organizzazione_id INTO v_org_contratto FROM nis2.contratto_fornitura c WHERE c.id = NEW.contratto_id;

    IF v_org_asset IS NULL OR v_org_contratto IS NULL THEN
        RETURN NEW;  -- gestito dalla FK
    END IF;

    IF v_org_asset <> v_org_contratto THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS001',
            MESSAGE = format('L''asset %s (organizzazione %s) non può essere collegato al contratto %s (organizzazione %s)',
                             NEW.asset_id, v_org_asset, NEW.contratto_id, v_org_contratto),
            HINT    = 'Asset e contratto devono appartenere alla stessa organizzazione.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_asset_fornitura_coerenza
    BEFORE INSERT OR UPDATE OF asset_id, contratto_id ON nis2.asset_fornitura
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_asset_fornitura_coerenza();

-- B.4 Categoria diversa dalla pre-assegnata: motivazione obbligatoria ----------------
-- (art. 3, c. 3 Determinazione ACN 155238/2026: il soggetto conserva la valutazione)
-- I servizi soggetti al Perimetro sono esclusi: la categoria ALTO è imposta dal CHECK
-- ck_servizio_perimetro e non richiede una valutazione del soggetto.
CREATE OR REPLACE FUNCTION nis2.fn_trg_servizio_categoria()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_predefinita varchar;
BEGIN
    IF NEW.soggetto_perimetro THEN
        RETURN NEW;
    END IF;

    v_predefinita := nis2.fn_categoria_predefinita(NEW.organizzazione_id, NEW.macro_area_codice);

    IF NEW.categoria_codice IS DISTINCT FROM v_predefinita
       AND nullif(btrim(NEW.motivazione_scostamento), '') IS NULL THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS003',
            MESSAGE = format('Servizio %s: categoria %s diversa dalla pre-assegnata %s per la macro-area %s senza motivazione',
                             NEW.codice, NEW.categoria_codice, coalesce(v_predefinita, '(nessuna)'), NEW.macro_area_codice),
            HINT    = 'Valorizzare motivazione_scostamento con gli estremi della valutazione d''impatto.';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_servizio_categoria
    BEFORE INSERT OR UPDATE OF macro_area_codice, categoria_codice, motivazione_scostamento, soggetto_perimetro
    ON nis2.servizio
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_servizio_categoria();

-- B.5 L'organizzazione di appartenenza non è modificabile ----------------------------
-- Spostare un asset/servizio/contratto tra organizzazioni invaliderebbe le relazioni
-- già verificate dai trigger B.1-B.3: si richiede cancellazione e nuovo inserimento.
CREATE OR REPLACE FUNCTION nis2.fn_trg_organizzazione_immutabile()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.organizzazione_id IS DISTINCT FROM OLD.organizzazione_id THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS006',
            MESSAGE = format('%s id=%s: l''organizzazione di appartenenza non è modificabile', TG_TABLE_NAME, OLD.id);
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_asset_org_immutabile
    BEFORE UPDATE OF organizzazione_id ON nis2.asset
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_organizzazione_immutabile();
CREATE TRIGGER trg_c_servizio_org_immutabile
    BEFORE UPDATE OF organizzazione_id ON nis2.servizio
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_organizzazione_immutabile();
CREATE TRIGGER trg_c_contratto_org_immutabile
    BEFORE UPDATE OF organizzazione_id ON nis2.contratto_fornitura
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_organizzazione_immutabile();
CREATE TRIGGER trg_c_incarico_org_immutabile
    BEFORE UPDATE OF organizzazione_id ON nis2.incarico
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_organizzazione_immutabile();

-- =============================================================================
-- C. VERSIONING DEI RECORD
-- =============================================================================
-- INSERT: versione = 1 e metadati di audit imposti dal database (non falsificabili).
-- UPDATE: - controllo ottimistico: se l'applicazione include "versione = <valore letto>"
--           e nel frattempo il record è cambiato, NEW.versione <> OLD.versione -> NS007;
--         - le modifiche prive di effetto sono scartate (nessuna nuova versione);
--         - altrimenti versione + 1, modificato_il, modificato_da.
CREATE OR REPLACE FUNCTION nis2.fn_trg_versioning()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        NEW.versione      := 1;
        NEW.creato_il     := now();
        NEW.modificato_il := now();
        NEW.modificato_da := nis2.fn_utente_corrente();
        RETURN NEW;
    END IF;

    IF NEW.versione IS DISTINCT FROM OLD.versione THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS007',
            MESSAGE = format('Conflitto di versione su %s id=%s: versione attesa %s, versione presente %s',
                             TG_TABLE_NAME, OLD.id, NEW.versione, OLD.versione),
            HINT    = 'Il record è stato modificato da un''altra transazione: rileggerlo e ripetere la modifica.';
    END IF;

    -- I metadati non sono modificabili dall'applicazione
    NEW.creato_il     := OLD.creato_il;
    NEW.modificato_il := OLD.modificato_il;
    NEW.modificato_da := OLD.modificato_da;

    IF NEW IS NOT DISTINCT FROM OLD THEN
        RETURN NULL;  -- nessuna modifica effettiva: la riga non viene riscritta
    END IF;

    NEW.versione      := OLD.versione + 1;
    NEW.modificato_il := now();
    NEW.modificato_da := nis2.fn_utente_corrente();
    RETURN NEW;
END;
$$;
COMMENT ON FUNCTION nis2.fn_trg_versioning()
    IS 'Trigger BEFORE INSERT/UPDATE: numero di versione, metadati di audit e controllo ottimistico della concorrenza';

CREATE TRIGGER trg_v_organizzazione      BEFORE INSERT OR UPDATE ON nis2.organizzazione      FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_persona             BEFORE INSERT OR UPDATE ON nis2.persona             FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_incarico            BEFORE INSERT OR UPDATE ON nis2.incarico            FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_asset               BEFORE INSERT OR UPDATE ON nis2.asset               FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_servizio            BEFORE INSERT OR UPDATE ON nis2.servizio            FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_fornitore           BEFORE INSERT OR UPDATE ON nis2.fornitore           FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();
CREATE TRIGGER trg_v_contratto_fornitura BEFORE INSERT OR UPDATE ON nis2.contratto_fornitura FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_versioning();

-- =============================================================================
-- D. STORICO DELLE MODIFICHE (AUDIT TRAIL APPEND-ONLY)
-- =============================================================================
-- Trigger generico AFTER: registra l'immagine JSONB prima/dopo, i campi variati e
-- l'organizzazione interessata. SECURITY DEFINER: gli utenti applicativi non hanno
-- privilegi di scrittura diretta su storico_modifiche (vedi 07_sicurezza.sql).
CREATE OR REPLACE FUNCTION nis2.fn_trg_storico()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_prec  jsonb;
    v_nuovi jsonb;
    v_dati  jsonb;
    v_campi text[];
    v_org   bigint;
BEGIN
    -- Il contenuto CSV dei profili non è duplicato nello storico: ne resta l'impronta SHA-256
    IF TG_OP IN ('UPDATE', 'DELETE') THEN
        v_prec := to_jsonb(OLD) - 'contenuto_csv';
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        v_nuovi := to_jsonb(NEW) - 'contenuto_csv';
    END IF;

    IF TG_OP = 'UPDATE' THEN
        SELECT array_agg(n.key ORDER BY n.key)
          INTO v_campi
          FROM jsonb_each(v_nuovi) AS n
         WHERE n.key NOT IN ('versione', 'modificato_il', 'modificato_da')
           AND (n.value IS DISTINCT FROM (v_prec -> n.key));
        IF v_campi IS NULL THEN
            RETURN NULL;  -- solo metadati variati: nulla da registrare
        END IF;
    END IF;

    v_dati := coalesce(v_nuovi, v_prec);

    -- Organizzazione interessata: diretta oppure ricavata dalle entità collegate.
    -- Per le tabelle associative si prova da entrambi i lati (in caso di cancellazione
    -- a cascata uno dei due potrebbe essere già stato eliminato).
    v_org := CASE TG_TABLE_NAME
        WHEN 'organizzazione' THEN (v_dati ->> 'id')::bigint
        WHEN 'servizio_asset' THEN coalesce(
            (SELECT s.organizzazione_id FROM nis2.servizio s WHERE s.id = (v_dati ->> 'servizio_id')::bigint),
            (SELECT a.organizzazione_id FROM nis2.asset a    WHERE a.id = (v_dati ->> 'asset_id')::bigint))
        WHEN 'dipendenza_asset' THEN coalesce(
            (SELECT a.organizzazione_id FROM nis2.asset a WHERE a.id = (v_dati ->> 'asset_id')::bigint),
            (SELECT a.organizzazione_id FROM nis2.asset a WHERE a.id = (v_dati ->> 'asset_richiesto_id')::bigint))
        WHEN 'asset_fornitura' THEN coalesce(
            (SELECT a.organizzazione_id FROM nis2.asset a               WHERE a.id = (v_dati ->> 'asset_id')::bigint),
            (SELECT c.organizzazione_id FROM nis2.contratto_fornitura c WHERE c.id = (v_dati ->> 'contratto_id')::bigint))
        ELSE (v_dati ->> 'organizzazione_id')::bigint   -- NULL per persona e fornitore (anagrafiche condivise)
    END;

    INSERT INTO nis2.storico_modifiche
        (tabella, record_id, organizzazione_id, operazione, versione,
         dati_precedenti, dati_nuovi, campi_modificati, utente)
    VALUES
        (TG_TABLE_NAME, (v_dati ->> 'id')::bigint, v_org, left(TG_OP, 1), (v_dati ->> 'versione')::integer,
         v_prec, v_nuovi, v_campi, nis2.fn_utente_corrente());

    RETURN NULL;  -- valore ignorato nei trigger AFTER
END;
$$;
COMMENT ON FUNCTION nis2.fn_trg_storico()
    IS 'Trigger AFTER INSERT/UPDATE/DELETE: registra la modifica in storico_modifiche (append-only)';

CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.organizzazione         FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.organizzazione_settore FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.persona                FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.incarico               FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.asset                  FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.servizio               FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.servizio_asset         FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.dipendenza_asset       FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.fornitore              FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.contratto_fornitura    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.asset_fornitura        FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();
CREATE TRIGGER trg_z_storico AFTER INSERT OR UPDATE OR DELETE ON nis2.profilo_acn            FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico();

-- Lo storico è append-only: nessuna modifica, cancellazione o svuotamento -------------
CREATE OR REPLACE FUNCTION nis2.fn_trg_storico_immutabile()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION USING
        ERRCODE = 'NS005',
        MESSAGE = format('Il registro storico_modifiche è append-only: operazione %s non consentita', TG_OP);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_storico_immutabile
    BEFORE UPDATE OR DELETE ON nis2.storico_modifiche
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_storico_immutabile();
CREATE TRIGGER trg_storico_no_truncate
    BEFORE TRUNCATE ON nis2.storico_modifiche
    FOR EACH STATEMENT EXECUTE FUNCTION nis2.fn_trg_storico_immutabile();

-- =============================================================================
-- E. IMMUTABILITÀ DEI PROFILI ACN
-- =============================================================================
-- - il contenuto (CSV, impronta, riferimenti) non è mai modificabile dopo la generazione;
-- - transizioni di stato ammesse: BOZZA -> VALIDATO -> INVIATO;
-- - un profilo INVIATO è completamente immutabile;
-- - si possono cancellare solo le BOZZE.
CREATE OR REPLACE FUNCTION nis2.fn_trg_profilo_acn_immutabile()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        IF OLD.stato <> 'BOZZA' THEN
            RAISE EXCEPTION USING
                ERRCODE = 'NS004',
                MESSAGE = format('Profilo %s in stato %s: è possibile cancellare solo le bozze', OLD.id, OLD.stato);
        END IF;
        RETURN OLD;
    END IF;

    IF OLD.stato = 'INVIATO' THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS004',
            MESSAGE = format('Profilo %s già inviato ad ACN: non modificabile', OLD.id),
            HINT    = 'Generare una nuova versione del profilo con fn_genera_profilo.';
    END IF;

    IF (NEW.organizzazione_id, NEW.tipo_comunicazione, NEW.anno_riferimento, NEW.numero_versione,
        NEW.data_riferimento, NEW.contenuto_csv, NEW.impronta_sha256, NEW.numero_righe,
        NEW.generato_il, NEW.generato_da)
       IS DISTINCT FROM
       (OLD.organizzazione_id, OLD.tipo_comunicazione, OLD.anno_riferimento, OLD.numero_versione,
        OLD.data_riferimento, OLD.contenuto_csv, OLD.impronta_sha256, OLD.numero_righe,
        OLD.generato_il, OLD.generato_da) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS004',
            MESSAGE = format('Profilo %s: il contenuto generato non è modificabile', OLD.id);
    END IF;

    IF NOT (NEW.stato = OLD.stato
            OR (OLD.stato = 'BOZZA'    AND NEW.stato = 'VALIDATO')
            OR (OLD.stato = 'VALIDATO' AND NEW.stato = 'INVIATO')) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS004',
            MESSAGE = format('Profilo %s: transizione di stato %s -> %s non ammessa', OLD.id, OLD.stato, NEW.stato);
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_c_profilo_acn_immutabile
    BEFORE UPDATE OR DELETE ON nis2.profilo_acn
    FOR EACH ROW EXECUTE FUNCTION nis2.fn_trg_profilo_acn_immutabile();
