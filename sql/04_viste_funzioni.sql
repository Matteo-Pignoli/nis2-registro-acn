-- =============================================================================
-- Registro NIS2 / ACN - 04_viste_funzioni.sql
-- Viste e funzioni che producono le porzioni del profilo ACN:
--   v_punti_contatto          responsabilità e punti di contatto in carica alla data
--   v_asset_criticita         criticità dichiarata, derivata dai servizi ed ereditata
--   v_asset_critici           elenco asset critici (criticità effettiva >= ALTA)
--   v_servizi_erogati         elenco categorizzato di attività e servizi (art. 30)
--   v_dipendenze_terze_parti  forniture in vigore con impatto su asset e servizi
--   v_risorse_internet        spazi di indirizzamento IP pubblici e nomi di dominio
--   v_controlli_qualita       controlli bloccanti e avvisi prima dell'invio
--   v_profilo_acn_righe       tracciato unico del profilo (una riga per voce)
--   fn_profilo_acn_csv        documento CSV del profilo con i campi minimi
--   fn_elenco_categorizzato_csv  CSV dell'elenco categorizzato (tracciato ACN)
--   fn_genera_profilo / fn_valida_profilo / fn_registra_invio  snapshot versionati
--   fn_stato_alla_data        ricostruzione di un record a un istante passato
--
-- Tutte le viste sono "alla data": usano nis2.fn_data_riferimento(), che vale
-- current_date salvo diversa impostazione (SET nis2.data_riferimento = 'AAAA-MM-GG').
-- =============================================================================

-- =============================================================================
-- 1. FUNZIONI DI UTILITÀ
-- =============================================================================

-- Paese nello Spazio economico europeo (UE 27 + Islanda, Liechtenstein, Norvegia)
CREATE OR REPLACE FUNCTION nis2.fn_paese_see(p_paese varchar)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT p_paese = ANY (ARRAY[
        'AT','BE','BG','CY','CZ','DE','DK','EE','ES','FI','FR','GR','HR','HU','IE','IT',
        'LT','LU','LV','MT','NL','PL','PT','RO','SE','SI','SK',
        'IS','LI','NO']);
$$;
COMMENT ON FUNCTION nis2.fn_paese_see(varchar)
    IS 'Vero se il codice ISO 3166-1 alpha-2 appartiene allo Spazio economico europeo';

-- Campo CSV secondo RFC 4180, con neutralizzazione della "CSV/formula injection":
--   - NULL diventa campo vuoto;
--   - valori che iniziano con = @ TAB CR, oppure + - seguiti da un carattere non numerico,
--     sono prefissati da un apice (raccomandazione OWASP) per impedire che un foglio
--     di calcolo li interpreti come formule; "+39 06..." resta invariato;
--   - campi contenenti separatore, doppi apici, CR o LF sono racchiusi tra doppi apici
--     e i doppi apici interni sono raddoppiati.
CREATE OR REPLACE FUNCTION nis2.fn_csv_campo(p_valore text, p_separatore text DEFAULT ';')
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE
               WHEN v.x IS NULL THEN ''
               WHEN strpos(v.x, p_separatore) > 0 OR strpos(v.x, '"') > 0
                    OR strpos(v.x, chr(10)) > 0 OR strpos(v.x, chr(13)) > 0
                   THEN '"' || replace(v.x, '"', '""') || '"'
               ELSE v.x
           END
      FROM (SELECT CASE
                       WHEN p_valore ~ '^[=@]'
                            OR p_valore ~ '^[+-][^0-9 ]'
                            OR left(p_valore, 1) IN (chr(9), chr(13))
                           THEN '''' || p_valore
                       ELSE p_valore
                   END AS x) AS v;
$$;
COMMENT ON FUNCTION nis2.fn_csv_campo(text, text)
    IS 'Formatta un valore come campo CSV (RFC 4180) neutralizzando la formula injection';

-- Riga CSV da un elenco variabile di campi
CREATE OR REPLACE FUNCTION nis2.fn_csv_riga(p_separatore text, VARIADIC p_campi text[])
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT string_agg(nis2.fn_csv_campo(t.campo, p_separatore), p_separatore ORDER BY t.n)
      FROM unnest(p_campi) WITH ORDINALITY AS t(campo, n);
$$;
COMMENT ON FUNCTION nis2.fn_csv_riga(text, text[])
    IS 'Compone una riga CSV dai campi passati (ordine preservato)';

-- =============================================================================
-- 2. RESPONSABILITÀ E PUNTI DI CONTATTO
-- =============================================================================
CREATE OR REPLACE VIEW nis2.v_punti_contatto AS
SELECT i.organizzazione_id,
       o.codice_fiscale                 AS organizzazione_cf,
       o.denominazione                  AS organizzazione,
       r.codice                         AS ruolo_codice,
       r.denominazione                  AS ruolo,
       r.ordine                         AS ruolo_ordine,
       r.obbligatorio,
       p.id                             AS persona_id,
       p.nome,
       p.cognome,
       p.codice_fiscale                 AS persona_codice_fiscale,
       p.email,
       p.pec,
       p.telefono,
       p.qualifica,
       i.id                             AS incarico_id,
       i.data_inizio,
       i.data_fine,
       i.atto_nomina
  FROM nis2.incarico i
  JOIN nis2.organizzazione o ON o.id = i.organizzazione_id
  JOIN nis2.ruolo r          ON r.codice = i.ruolo_codice
  JOIN nis2.persona p        ON p.id = i.persona_id
 WHERE i.data_inizio <= nis2.fn_data_riferimento()
   AND (i.data_fine IS NULL OR i.data_fine >= nis2.fn_data_riferimento());
COMMENT ON VIEW nis2.v_punti_contatto
    IS 'Incarichi in corso alla data di riferimento (rappresentante legale, punto di contatto, sostituto, referenti)';

-- =============================================================================
-- 3. ASSET E CRITICITÀ
-- =============================================================================
-- La criticità effettiva di un asset è il massimo fra:
--   a) criticità dichiarata      = GREATEST(riservatezza, integrità, disponibilità);
--   b) criticità da servizi      = livello della categoria dei servizi supportati
--                                  (supporto SECONDARIO: un livello in meno);
--   c) criticità ereditata       = criticità (a o b) degli asset che ne dipendono,
--                                  direttamente o transitivamente.
-- Esempio: uno switch dichiarato "medio" da cui dipende lo SCADA "critico" è critico.
-- Le scale sono allineate: categoria MINIMO..ALTO (1..4) <-> criticità BASSA..CRITICA (1..4).
CREATE OR REPLACE VIEW nis2.v_asset_criticita AS
WITH RECURSIVE
asset_in_esercizio AS (
    SELECT a.id, a.organizzazione_id, a.riservatezza, a.integrita, a.disponibilita
      FROM nis2.asset a
     WHERE (a.data_attivazione IS NULL OR a.data_attivazione <= nis2.fn_data_riferimento())
       AND (a.data_dismissione IS NULL OR a.data_dismissione > nis2.fn_data_riferimento())
),
base AS (
    SELECT ae.id,
           ae.organizzazione_id,
           GREATEST(ae.riservatezza, ae.integrita, ae.disponibilita)::integer AS crit_dichiarata,
           max(CASE WHEN sa.tipo_supporto = 'PRIMARIO' THEN cr.livello::integer
                    ELSE cr.livello::integer - 1
               END) AS crit_da_servizi
      FROM asset_in_esercizio ae
      LEFT JOIN nis2.servizio_asset sa     ON sa.asset_id = ae.id
      LEFT JOIN nis2.servizio s            ON s.id = sa.servizio_id AND s.stato <> 'CESSATO'
      LEFT JOIN nis2.categoria_rilevanza cr ON cr.codice = s.categoria_codice
     GROUP BY ae.id, ae.organizzazione_id, ae.riservatezza, ae.integrita, ae.disponibilita
),
-- Propagazione lungo il grafo: la criticità di chi dipende "scende" su ciò da cui dipende.
-- UNION (e non UNION ALL) elimina i duplicati (asset, livello): la ricorsione termina sempre.
propagazione(asset_id, criticita) AS (
    SELECT b.id, GREATEST(b.crit_dichiarata, coalesce(b.crit_da_servizi, 0))
      FROM base b
    UNION
    SELECT d.asset_richiesto_id, p.criticita
      FROM propagazione p
      JOIN nis2.dipendenza_asset d   ON d.asset_id = p.asset_id
      JOIN asset_in_esercizio ae     ON ae.id = d.asset_richiesto_id
),
massimi AS (
    SELECT pr.asset_id, max(pr.criticita) AS criticita_max
      FROM propagazione pr
     GROUP BY pr.asset_id
)
SELECT b.id                                               AS asset_id,
       b.organizzazione_id,
       b.crit_dichiarata::smallint                        AS criticita_dichiarata,
       CASE WHEN b.crit_da_servizi IS NULL THEN NULL
            ELSE GREATEST(b.crit_da_servizi, 1)
       END::smallint                                      AS criticita_da_servizi,
       GREATEST(m.criticita_max, 1)::smallint             AS criticita_effettiva,
       lc.codice                                          AS criticita_effettiva_codice,
       CASE WHEN m.criticita_max <= b.crit_dichiarata                 THEN 'DICHIARATA'
            WHEN m.criticita_max <= coalesce(b.crit_da_servizi, 0)    THEN 'SERVIZI'
            ELSE 'DIPENDENZE'
       END                                                AS origine_criticita,
       (m.criticita_max >= 3)                             AS critico
  FROM base b
  JOIN massimi m                ON m.asset_id = b.id
  JOIN nis2.livello_criticita lc ON lc.livello = GREATEST(m.criticita_max, 1);
COMMENT ON VIEW nis2.v_asset_criticita
    IS 'Criticità dichiarata, derivata dai servizi ed ereditata lungo il grafo delle dipendenze, per ogni asset in esercizio';

CREATE OR REPLACE VIEW nis2.v_asset_critici AS
SELECT a.organizzazione_id,
       o.codice_fiscale                 AS organizzazione_cf,
       o.denominazione                  AS organizzazione,
       a.id                             AS asset_id,
       a.codice,
       a.denominazione,
       a.descrizione,
       ta.codice                        AS tipo_asset_codice,
       ta.denominazione                 AS tipo_asset,
       ta.riferimento_fncs,
       a.riservatezza,
       a.integrita,
       a.disponibilita,
       vc.criticita_dichiarata,
       vc.criticita_da_servizi,
       vc.criticita_effettiva,
       lc.denominazione                 AS criticita,
       vc.origine_criticita,
       a.identificativo_tecnico,
       a.ubicazione,
       a.ambiente,
       a.stato,
       a.data_attivazione,
       a.responsabile_id,
       p.nome || ' ' || p.cognome       AS responsabile,
       p.email                          AS responsabile_email,
       -- I servizi del Perimetro concorrono alla criticità ma non sono elencati:
       -- ricadono nella disciplina del PSNC e non nei prodotti destinati alla piattaforma NIS.
       (SELECT string_agg(DISTINCT s.codice::text, ', ' ORDER BY s.codice::text)
          FROM nis2.servizio_asset sa
          JOIN nis2.servizio s ON s.id = sa.servizio_id
         WHERE sa.asset_id = a.id
           AND s.stato <> 'CESSATO'
           AND NOT s.soggetto_perimetro) AS servizi_supportati,
       (SELECT string_agg(DISTINCT f.denominazione::text, ', ' ORDER BY f.denominazione::text)
          FROM nis2.asset_fornitura af
          JOIN nis2.contratto_fornitura c ON c.id = af.contratto_id
          JOIN nis2.fornitore f           ON f.id = c.fornitore_id
         WHERE af.asset_id = a.id
           AND c.data_inizio <= nis2.fn_data_riferimento()
           AND (c.data_fine IS NULL OR c.data_fine >= nis2.fn_data_riferimento())) AS fornitori
  FROM nis2.v_asset_criticita vc
  JOIN nis2.asset a              ON a.id = vc.asset_id
  JOIN nis2.organizzazione o     ON o.id = a.organizzazione_id
  JOIN nis2.tipo_asset ta        ON ta.codice = a.tipo_asset_codice
  JOIN nis2.livello_criticita lc ON lc.livello = vc.criticita_effettiva
  LEFT JOIN nis2.persona p       ON p.id = a.responsabile_id
 WHERE vc.critico;
COMMENT ON VIEW nis2.v_asset_critici
    IS 'Asset critici per organizzazione (criticità effettiva ALTA o CRITICA) con responsabile, servizi e fornitori';

CREATE OR REPLACE VIEW nis2.v_risorse_internet AS
SELECT a.organizzazione_id,
       o.codice_fiscale                 AS organizzazione_cf,
       o.denominazione                  AS organizzazione,
       a.id                             AS asset_id,
       a.codice,
       ta.codice                        AS tipo_asset_codice,
       ta.denominazione                 AS tipo_asset,
       a.identificativo_tecnico,
       a.denominazione,
       a.descrizione,
       p.nome || ' ' || p.cognome       AS responsabile,
       p.email                          AS responsabile_email
  FROM nis2.asset a
  JOIN nis2.organizzazione o ON o.id = a.organizzazione_id
  JOIN nis2.tipo_asset ta    ON ta.codice = a.tipo_asset_codice
  LEFT JOIN nis2.persona p   ON p.id = a.responsabile_id
 WHERE a.tipo_asset_codice IN ('IP_PUBBLICO', 'DOMINIO')
   AND (a.data_attivazione IS NULL OR a.data_attivazione <= nis2.fn_data_riferimento())
   AND (a.data_dismissione IS NULL OR a.data_dismissione > nis2.fn_data_riferimento());
COMMENT ON VIEW nis2.v_risorse_internet
    IS 'Spazi di indirizzamento IP pubblici e nomi di dominio in uso alla data (aggiornamento annuale, art. 7 D.Lgs. 138/2024)';

-- =============================================================================
-- 4. SERVIZI EROGATI (ELENCO CATEGORIZZATO)
-- =============================================================================
CREATE OR REPLACE VIEW nis2.v_servizi_erogati AS
SELECT s.organizzazione_id,
       o.codice_fiscale                 AS organizzazione_cf,
       o.denominazione                  AS organizzazione,
       s.id                             AS servizio_id,
       s.codice,
       s.denominazione,
       s.descrizione,
       ma.codice                        AS macro_area_codice,
       ma.denominazione                 AS macro_area,
       ma.ordine                        AS macro_area_ordine,
       nis2.fn_modello_organizzazione(s.organizzazione_id) AS modello,
       cp.categoria_codice              AS categoria_preassegnata_codice,
       crp.denominazione                AS categoria_preassegnata,
       s.categoria_codice               AS categoria_attribuita_codice,
       cra.denominazione                AS categoria_attribuita,
       cra.livello                      AS categoria_livello,
       (s.categoria_codice IS DISTINCT FROM cp.categoria_codice) AS scostamento,
       s.motivazione_scostamento,
       s.ambito,
       s.soggetto_perimetro,
       NOT s.soggetto_perimetro         AS incluso_elenco_acn,
       s.stato,
       s.rto_ore,
       s.rpo_ore,
       s.responsabile_id,
       p.nome || ' ' || p.cognome       AS responsabile,
       p.email                          AS responsabile_email,
       (SELECT count(*)
          FROM nis2.servizio_asset sa
         WHERE sa.servizio_id = s.id)   AS numero_asset
  FROM nis2.servizio s
  JOIN nis2.organizzazione o            ON o.id = s.organizzazione_id
  JOIN nis2.macro_area ma               ON ma.codice = s.macro_area_codice
  JOIN nis2.categoria_rilevanza cra     ON cra.codice = s.categoria_codice
  JOIN nis2.persona p                   ON p.id = s.responsabile_id
  LEFT JOIN nis2.categoria_predefinita cp
         ON cp.macro_area_codice = s.macro_area_codice
        AND cp.modello_codice = nis2.fn_modello_organizzazione(s.organizzazione_id)
  LEFT JOIN nis2.categoria_rilevanza crp ON crp.codice = cp.categoria_codice
 WHERE s.stato <> 'CESSATO';
COMMENT ON VIEW nis2.v_servizi_erogati
    IS 'Attività e servizi con macro-area, categoria pre-assegnata e attribuita (art. 30); i servizi del Perimetro sono esclusi dall''elenco ACN';

-- =============================================================================
-- 5. DIPENDENZE DA TERZE PARTI
-- =============================================================================
-- Per ogni contratto in vigore: asset forniti direttamente, asset impattati
-- transitivamente (asset che dipendono da quelli forniti) e servizi impattati.
CREATE OR REPLACE VIEW nis2.v_dipendenze_terze_parti AS
WITH RECURSIVE
contratti_in_vigore AS (
    SELECT c.*
      FROM nis2.contratto_fornitura c
     WHERE c.data_inizio <= nis2.fn_data_riferimento()
       AND (c.data_fine IS NULL OR c.data_fine >= nis2.fn_data_riferimento())
),
asset_in_esercizio AS (
    SELECT a.id
      FROM nis2.asset a
     WHERE (a.data_attivazione IS NULL OR a.data_attivazione <= nis2.fn_data_riferimento())
       AND (a.data_dismissione IS NULL OR a.data_dismissione > nis2.fn_data_riferimento())
),
-- Asset forniti e asset che ne dipendono (a ritroso lungo il grafo), solo se in esercizio
impatto(contratto_id, asset_id) AS (
    SELECT af.contratto_id, af.asset_id
      FROM nis2.asset_fornitura af
      JOIN contratti_in_vigore civ ON civ.id = af.contratto_id
      JOIN asset_in_esercizio ae   ON ae.id = af.asset_id
    UNION
    SELECT i.contratto_id, d.asset_id
      FROM impatto i
      JOIN nis2.dipendenza_asset d ON d.asset_richiesto_id = i.asset_id
      JOIN asset_in_esercizio ae   ON ae.id = d.asset_id
),
asset_diretti AS (
    SELECT af.contratto_id,
           string_agg((a.codice || ' (' || af.ruolo_fornitore || ')')::text, ', '
                      ORDER BY (a.codice || ' (' || af.ruolo_fornitore || ')')::text) AS asset_forniti
      FROM nis2.asset_fornitura af
      JOIN nis2.asset a ON a.id = af.asset_id
     GROUP BY af.contratto_id
),
asset_impattati AS (
    SELECT i.contratto_id, count(DISTINCT i.asset_id) AS numero_asset_impattati
      FROM impatto i
     GROUP BY i.contratto_id
),
servizi_impattati AS (
    SELECT i.contratto_id,
           string_agg(DISTINCT s.codice::text, ', ' ORDER BY s.codice::text)
               FILTER (WHERE NOT s.soggetto_perimetro)                      AS servizi,
           max(cr.livello)                                                  AS max_livello
      FROM impatto i
      JOIN nis2.servizio_asset sa       ON sa.asset_id = i.asset_id
      JOIN nis2.servizio s              ON s.id = sa.servizio_id AND s.stato <> 'CESSATO'
      JOIN nis2.categoria_rilevanza cr  ON cr.codice = s.categoria_codice
     GROUP BY i.contratto_id
)
SELECT civ.organizzazione_id,
       o.codice_fiscale                 AS organizzazione_cf,
       o.denominazione                  AS organizzazione,
       civ.id                           AS contratto_id,
       civ.codice                       AS contratto_codice,
       civ.oggetto,
       f.id                             AS fornitore_id,
       f.denominazione                  AS fornitore,
       f.identificativo_fiscale,
       f.paese,
       f.certificazione_iso27001,
       tf.codice                        AS tipo_fornitura_codice,
       tf.denominazione                 AS tipo_fornitura,
       civ.criticita,
       lc.denominazione                 AS criticita_denominazione,
       civ.clausole_sicurezza,
       civ.localizzazione_dati,
       (civ.localizzazione_dati IS NOT NULL
        AND NOT nis2.fn_paese_see(civ.localizzazione_dati)) AS dati_extra_see,
       civ.data_inizio,
       civ.data_fine,
       rf.nome || ' ' || rf.cognome     AS referente_fornitore,
       rf.email                         AS referente_fornitore_email,
       rf.telefono                      AS referente_fornitore_telefono,
       ri.nome || ' ' || ri.cognome     AS referente_interno,
       ri.email                         AS referente_interno_email,
       ad.asset_forniti,
       coalesce(ai.numero_asset_impattati, 0) AS numero_asset_impattati,
       si.servizi                       AS servizi_impattati,
       crs.denominazione                AS categoria_massima_servizi_impattati
  FROM contratti_in_vigore civ
  JOIN nis2.organizzazione o       ON o.id = civ.organizzazione_id
  JOIN nis2.fornitore f            ON f.id = civ.fornitore_id
  JOIN nis2.tipo_fornitura tf      ON tf.codice = civ.tipo_fornitura_codice
  JOIN nis2.livello_criticita lc   ON lc.livello = civ.criticita
  JOIN nis2.persona rf             ON rf.id = civ.referente_fornitore_id
  LEFT JOIN nis2.persona ri        ON ri.id = civ.referente_interno_id
  LEFT JOIN asset_diretti ad       ON ad.contratto_id = civ.id
  LEFT JOIN asset_impattati ai     ON ai.contratto_id = civ.id
  LEFT JOIN servizi_impattati si   ON si.contratto_id = civ.id
  LEFT JOIN nis2.categoria_rilevanza crs ON crs.livello = si.max_livello;
COMMENT ON VIEW nis2.v_dipendenze_terze_parti
    IS 'Forniture in vigore alla data con referenti, asset forniti, asset e servizi impattati (GV.SC-04, ID.AM-04)';

-- =============================================================================
-- 6. CONTROLLI DI QUALITÀ PRE-INVIO
-- =============================================================================
-- gravita = BLOCCANTE impedisce la validazione del profilo (fn_valida_profilo);
-- gravita = AVVISO segnala punti di attenzione per il referente.
CREATE OR REPLACE VIEW nis2.v_controlli_qualita AS
-- QC01: ruolo obbligatorio senza incarico in corso
SELECT o.id                                        AS organizzazione_id,
       'BLOCCANTE'::text                           AS gravita,
       'QC01'::text                                AS codice_controllo,
       ('ruolo:' || r.codice)::text                AS oggetto,
       format('Nessun incarico in corso per il ruolo obbligatorio "%s"', r.denominazione) AS messaggio
  FROM nis2.organizzazione o
 CROSS JOIN nis2.ruolo r
 WHERE o.stato = 'ATTIVA'
   AND r.obbligatorio
   AND NOT EXISTS (SELECT 1
                     FROM nis2.v_punti_contatto pc
                    WHERE pc.organizzazione_id = o.id
                      AND pc.ruolo_codice = r.codice)
UNION ALL
-- QC02: settore principale non indicato (serve a determinare il modello di categorizzazione)
SELECT o.id, 'BLOCCANTE', 'QC02', 'organizzazione:' || o.codice_fiscale,
       'Settore principale non indicato: il modello di categorizzazione è determinato in via residuale'
  FROM nis2.organizzazione o
 WHERE o.stato = 'ATTIVA'
   AND NOT EXISTS (SELECT 1
                     FROM nis2.organizzazione_settore os
                    WHERE os.organizzazione_id = o.id
                      AND os.principale)
UNION ALL
-- QC03: categoria diversa dalla pre-assegnata senza motivazione
--       (può emergere se cambia il settore principale dopo l'inserimento del servizio)
SELECT se.organizzazione_id, 'BLOCCANTE', 'QC03', 'servizio:' || se.codice,
       format('Servizio %s: categoria %s diversa dalla pre-assegnata %s senza motivazione',
              se.codice, se.categoria_attribuita, coalesce(se.categoria_preassegnata, '(nessuna)'))
  FROM nis2.v_servizi_erogati se
 WHERE se.incluso_elenco_acn
   AND se.scostamento
   AND nullif(btrim(se.motivazione_scostamento), '') IS NULL
UNION ALL
-- QC04: asset critico senza responsabile (tipicamente criticità ereditata)
SELECT ac.organizzazione_id, 'AVVISO', 'QC04', 'asset:' || ac.codice,
       format('Asset %s critico (%s, origine %s) senza responsabile', ac.codice, ac.criticita, ac.origine_criticita)
  FROM nis2.v_asset_critici ac
 WHERE ac.responsabile_id IS NULL
UNION ALL
-- QC05: fornitura critica priva di clausole contrattuali di sicurezza (GV.SC-05)
SELECT dt.organizzazione_id, 'AVVISO', 'QC05', 'contratto:' || dt.contratto_codice,
       format('Fornitura %s (%s) con criticità %s priva di clausole di sicurezza',
              dt.contratto_codice, dt.fornitore, dt.criticita_denominazione)
  FROM nis2.v_dipendenze_terze_parti dt
 WHERE dt.criticita >= 3
   AND NOT dt.clausole_sicurezza
UNION ALL
-- QC06: dati trattati al di fuori dello Spazio economico europeo
SELECT dt.organizzazione_id, 'AVVISO', 'QC06', 'contratto:' || dt.contratto_codice,
       format('Fornitura %s (%s): dati trattati in %s, fuori dallo SEE',
              dt.contratto_codice, dt.fornitore, dt.localizzazione_dati)
  FROM nis2.v_dipendenze_terze_parti dt
 WHERE dt.dati_extra_see
UNION ALL
-- QC07: servizio senza asset di supporto censiti
SELECT se.organizzazione_id, 'AVVISO', 'QC07', 'servizio:' || se.codice,
       format('Servizio %s senza asset di supporto censiti', se.codice)
  FROM nis2.v_servizi_erogati se
 WHERE se.numero_asset = 0
UNION ALL
-- QC08: contratto scaduto ancora associato ad asset in esercizio
SELECT c.organizzazione_id, 'AVVISO', 'QC08', 'contratto:' || c.codice,
       format('Contratto %s scaduto il %s ma associato ad asset in esercizio: %s',
              c.codice, to_char(c.data_fine, 'DD/MM/YYYY'),
              string_agg(a.codice::text, ', ' ORDER BY a.codice::text))
  FROM nis2.contratto_fornitura c
  JOIN nis2.asset_fornitura af ON af.contratto_id = c.id
  JOIN nis2.asset a            ON a.id = af.asset_id
 WHERE c.data_fine < nis2.fn_data_riferimento()
   AND (a.data_attivazione IS NULL OR a.data_attivazione <= nis2.fn_data_riferimento())
   AND (a.data_dismissione IS NULL OR a.data_dismissione > nis2.fn_data_riferimento())
 GROUP BY c.organizzazione_id, c.id, c.codice, c.data_fine
UNION ALL
-- QC09: punto di contatto o sostituto senza codice fiscale
SELECT pc.organizzazione_id, 'AVVISO', 'QC09', 'incarico:' || pc.incarico_id,
       format('%s %s (%s) senza codice fiscale', pc.nome, pc.cognome, pc.ruolo)
  FROM nis2.v_punti_contatto pc
 WHERE pc.ruolo_codice IN ('PDC', 'SPDC')
   AND pc.persona_codice_fiscale IS NULL;
COMMENT ON VIEW nis2.v_controlli_qualita
    IS 'Controlli di qualità del registro: BLOCCANTE impedisce la validazione del profilo, AVVISO è informativo';

-- =============================================================================
-- 7. TRACCIATO UNICO DEL PROFILO ACN
-- =============================================================================
-- Una riga per voce del profilo, con un insieme di colonne comune a tutte le sezioni
-- (formato "lungo": le colonne non pertinenti a una sezione restano vuote).
--   1 ANAGRAFICA        dati identificativi del soggetto e settori
--   2 PUNTO_CONTATTO    responsabilità in carica
--   3 RISORSA_INTERNET  spazi IP pubblici e nomi di dominio
--   4 SERVIZIO          elenco categorizzato (esclusi i servizi del Perimetro)
--   5 ASSET_CRITICO     asset con criticità effettiva >= ALTA
--   6 TERZA_PARTE       forniture in vigore
CREATE OR REPLACE VIEW nis2.v_profilo_acn_righe AS
-- 1. Anagrafica
SELECT o.id                                              AS organizzazione_id,
       1                                                 AS ordine_sezione,
       'ANAGRAFICA'::text                                AS sezione,
       1::bigint                                         AS progressivo,
       o.codice_fiscale::text                            AS codice,
       o.denominazione::text                             AS denominazione,
       format('%s, %s %s (%s)', o.indirizzo_sede_legale, o.cap, o.comune, o.provincia) AS descrizione,
       NULL::text                                        AS macro_area,
       NULL::text                                        AS categoria_preassegnata,
       NULL::text                                        AS categoria_attribuita,
       NULL::text                                        AS motivazione_scostamento,
       (o.tipo_soggetto || ' - ' || o.dimensione)::text  AS tipologia,
       NULL::text                                        AS criticita,
       NULL::text                                        AS responsabile,
       o.domicilio_digitale::text                        AS email,
       o.telefono::text                                  AS telefono,
       NULL::text                                        AS terza_parte,
       o.partita_iva::text                               AS identificativo_fiscale,
       NULL::text                                        AS paese,
       to_char(o.data_inclusione_elenco, 'YYYY-MM-DD')   AS data_inizio,
       NULL::text                                        AS data_fine,
       concat_ws('; ',
           'Settori: ' || (SELECT string_agg(s.denominazione || coalesce(' / ' || ss.denominazione, '')
                                             || CASE WHEN os.principale THEN ' (principale)' ELSE '' END,
                                             ', ' ORDER BY os.principale DESC, s.allegato, s.numero, ss.codice)
                             FROM nis2.organizzazione_settore os
                             JOIN nis2.settore s           ON s.codice = os.settore_codice
                             LEFT JOIN nis2.sottosettore ss ON ss.codice = os.sottosettore_codice
                            WHERE os.organizzazione_id = o.id),
           'Modello di categorizzazione: ' || nis2.fn_modello_organizzazione(o.id))  AS note
  FROM nis2.organizzazione o
UNION ALL
-- 2. Punti di contatto e responsabilità
SELECT pc.organizzazione_id, 2, 'PUNTO_CONTATTO',
       row_number() OVER (PARTITION BY pc.organizzazione_id
                          ORDER BY pc.ruolo_ordine, pc.cognome, pc.nome, pc.data_inizio),
       pc.ruolo_codice,
       pc.nome || ' ' || pc.cognome,
       pc.ruolo,
       NULL, NULL, NULL, NULL,
       pc.qualifica,
       NULL, NULL,
       pc.email,
       pc.telefono,
       NULL,
       CASE WHEN pc.ruolo_codice IN ('PDC', 'SPDC') THEN pc.persona_codice_fiscale END,  -- minimizzazione (GDPR)
       NULL,
       to_char(pc.data_inizio, 'YYYY-MM-DD'),
       to_char(pc.data_fine, 'YYYY-MM-DD'),
       pc.atto_nomina
  FROM nis2.v_punti_contatto pc
UNION ALL
-- 3. Spazi di indirizzamento IP pubblici e nomi di dominio
SELECT ri.organizzazione_id, 3, 'RISORSA_INTERNET',
       row_number() OVER (PARTITION BY ri.organizzazione_id ORDER BY ri.tipo_asset_codice, ri.codice),
       ri.codice,
       ri.identificativo_tecnico,
       ri.denominazione,
       NULL, NULL, NULL, NULL,
       ri.tipo_asset,
       NULL,
       ri.responsabile,
       ri.responsabile_email,
       NULL, NULL, NULL, NULL, NULL, NULL,
       ri.descrizione
  FROM nis2.v_risorse_internet ri
UNION ALL
-- 4. Elenco categorizzato di attività e servizi
SELECT se.organizzazione_id, 4, 'SERVIZIO',
       row_number() OVER (PARTITION BY se.organizzazione_id ORDER BY se.macro_area_ordine, se.codice),
       se.codice,
       se.denominazione,
       se.descrizione,
       se.macro_area,
       se.categoria_preassegnata,
       se.categoria_attribuita,
       se.motivazione_scostamento,
       se.ambito,
       NULL,
       se.responsabile,
       se.responsabile_email,
       NULL, NULL, NULL, NULL, NULL, NULL,
       nullif(concat_ws('; ', 'RTO ' || se.rto_ore || ' h', 'RPO ' || se.rpo_ore || ' h'), '')
  FROM nis2.v_servizi_erogati se
 WHERE se.incluso_elenco_acn
UNION ALL
-- 5. Asset critici
SELECT ac.organizzazione_id, 5, 'ASSET_CRITICO',
       row_number() OVER (PARTITION BY ac.organizzazione_id ORDER BY ac.criticita_effettiva DESC, ac.codice),
       ac.codice,
       ac.denominazione,
       ac.descrizione,
       NULL, NULL, NULL, NULL,
       ac.tipo_asset || coalesce(' (' || ac.riferimento_fncs || ')', ''),
       ac.criticita || ' (origine: ' || ac.origine_criticita || ')',
       ac.responsabile,
       ac.responsabile_email,
       NULL,
       ac.fornitori,
       NULL, NULL,
       to_char(ac.data_attivazione, 'YYYY-MM-DD'),
       NULL,
       nullif(concat_ws('; ',
                        'Servizi: ' || ac.servizi_supportati,
                        'Identificativo: ' || ac.identificativo_tecnico,
                        'Ubicazione: ' || ac.ubicazione), '')
  FROM nis2.v_asset_critici ac
UNION ALL
-- 6. Dipendenze da terze parti
SELECT dt.organizzazione_id, 6, 'TERZA_PARTE',
       row_number() OVER (PARTITION BY dt.organizzazione_id
                          ORDER BY dt.criticita DESC, dt.fornitore, dt.contratto_codice),
       dt.contratto_codice,
       dt.oggetto,
       nullif(concat_ws('; ',
                        'Asset forniti: ' || dt.asset_forniti,
                        'Servizi impattati: ' || dt.servizi_impattati), ''),
       NULL, NULL, NULL, NULL,
       dt.tipo_fornitura,
       dt.criticita_denominazione,
       dt.referente_fornitore,
       dt.referente_fornitore_email,
       dt.referente_fornitore_telefono,
       dt.fornitore,
       dt.identificativo_fiscale,
       dt.paese,
       to_char(dt.data_inizio, 'YYYY-MM-DD'),
       to_char(dt.data_fine, 'YYYY-MM-DD'),
       concat_ws('; ',
                 'ISO/IEC 27001: ' || CASE WHEN dt.certificazione_iso27001 THEN 'sì' ELSE 'no' END,
                 'Clausole di sicurezza: ' || CASE WHEN dt.clausole_sicurezza THEN 'sì' ELSE 'no' END,
                 'Localizzazione dati: ' || dt.localizzazione_dati,
                 CASE WHEN dt.dati_extra_see THEN 'Trattamento extra SEE' END,
                 'Referente interno: ' || dt.referente_interno)
  FROM nis2.v_dipendenze_terze_parti dt;
COMMENT ON VIEW nis2.v_profilo_acn_righe
    IS 'Tracciato unico del profilo ACN: una riga per voce, sezioni ANAGRAFICA, PUNTO_CONTATTO, RISORSA_INTERNET, SERVIZIO, ASSET_CRITICO, TERZA_PARTE';

-- =============================================================================
-- 8. GENERAZIONE DEI DOCUMENTI CSV
-- =============================================================================
-- Documento CSV del profilo (RFC 4180: righe terminate da CRLF, prima riga di intestazione).
-- p_sezioni consente di estrarre solo alcune sezioni (NULL = tutte).
CREATE OR REPLACE FUNCTION nis2.fn_profilo_acn_csv(
    p_organizzazione_id bigint,
    p_separatore        text   DEFAULT ';',
    p_sezioni           text[] DEFAULT NULL)
RETURNS text
LANGUAGE sql
STABLE
AS $$
    SELECT nis2.fn_csv_riga(p_separatore,
               'sezione', 'progressivo', 'codice', 'denominazione', 'descrizione',
               'macro_area', 'categoria_preassegnata', 'categoria_attribuita', 'motivazione_scostamento',
               'tipologia', 'criticita', 'responsabile', 'email', 'telefono',
               'terza_parte', 'identificativo_fiscale', 'paese', 'data_inizio', 'data_fine', 'note')
           || E'\r\n'
           || coalesce(string_agg(
                  nis2.fn_csv_riga(p_separatore,
                      r.sezione, r.progressivo::text, r.codice, r.denominazione, r.descrizione,
                      r.macro_area, r.categoria_preassegnata, r.categoria_attribuita, r.motivazione_scostamento,
                      r.tipologia, r.criticita, r.responsabile, r.email, r.telefono,
                      r.terza_parte, r.identificativo_fiscale, r.paese, r.data_inizio, r.data_fine, r.note)
                  || E'\r\n',
                  '' ORDER BY r.ordine_sezione, r.progressivo), '')
      FROM nis2.v_profilo_acn_righe r
     WHERE r.organizzazione_id = p_organizzazione_id
       AND (p_sezioni IS NULL OR r.sezione = ANY (p_sezioni));
$$;
COMMENT ON FUNCTION nis2.fn_profilo_acn_csv(bigint, text, text[])
    IS 'Documento CSV (RFC 4180) del profilo ACN di un''organizzazione con i campi minimi di ciascuna sezione';

-- Elenco categorizzato con le intestazioni del modello ACN (art. 30 D.Lgs. 138/2024).
-- La categoria "attribuita" è valorizzata solo quando differisce dalla pre-assegnata.
CREATE OR REPLACE FUNCTION nis2.fn_elenco_categorizzato_csv(
    p_organizzazione_id bigint,
    p_separatore        text DEFAULT ';')
RETURNS text
LANGUAGE sql
STABLE
AS $$
    SELECT nis2.fn_csv_riga(p_separatore,
               'Macro-area', 'Denominazione', 'Descrizione',
               'Categoria di rilevanza pre-assegnata', 'Categoria di rilevanza attribuita',
               'Motivazione dello scostamento')
           || E'\r\n'
           || coalesce(string_agg(
                  nis2.fn_csv_riga(p_separatore,
                      se.macro_area, se.denominazione, se.descrizione,
                      se.categoria_preassegnata,
                      CASE WHEN se.scostamento THEN se.categoria_attribuita END,
                      CASE WHEN se.scostamento THEN se.motivazione_scostamento END)
                  || E'\r\n',
                  '' ORDER BY se.macro_area_ordine, se.codice), '')
      FROM nis2.v_servizi_erogati se
     WHERE se.organizzazione_id = p_organizzazione_id
       AND se.incluso_elenco_acn;
$$;
COMMENT ON FUNCTION nis2.fn_elenco_categorizzato_csv(bigint, text)
    IS 'CSV dell''elenco categorizzato di attività e servizi con le intestazioni del modello ACN';

-- Sezioni previste per ciascun tipo di comunicazione
CREATE OR REPLACE FUNCTION nis2.fn_sezioni_comunicazione(p_tipo text)
RETURNS text[]
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE p_tipo
               WHEN 'AGGIORNAMENTO_ANNUALE' THEN ARRAY['ANAGRAFICA', 'PUNTO_CONTATTO', 'RISORSA_INTERNET']
               WHEN 'CATEGORIZZAZIONE'      THEN ARRAY['SERVIZIO']
               ELSE NULL::text[]            -- PROFILO_COMPLETO: tutte le sezioni
           END;
$$;

-- Contenuto e numero di righe di una comunicazione (usati da generazione e validazione)
CREATE OR REPLACE FUNCTION nis2.fn_contenuto_profilo(p_organizzazione_id bigint, p_tipo text)
RETURNS text
LANGUAGE sql
STABLE
AS $$
    SELECT CASE p_tipo
               WHEN 'CATEGORIZZAZIONE' THEN nis2.fn_elenco_categorizzato_csv(p_organizzazione_id, ';')
               ELSE nis2.fn_profilo_acn_csv(p_organizzazione_id, ';', nis2.fn_sezioni_comunicazione(p_tipo))
           END;
$$;

CREATE OR REPLACE FUNCTION nis2.fn_numero_righe_profilo(p_organizzazione_id bigint, p_tipo text)
RETURNS integer
LANGUAGE sql
STABLE
AS $$
    SELECT count(*)::integer
      FROM nis2.v_profilo_acn_righe r
     WHERE r.organizzazione_id = p_organizzazione_id
       AND (nis2.fn_sezioni_comunicazione(p_tipo) IS NULL
            OR r.sezione = ANY (nis2.fn_sezioni_comunicazione(p_tipo)));
$$;

-- =============================================================================
-- 9. SNAPSHOT VERSIONATI DEI PROFILI (BOZZA -> VALIDATO -> INVIATO)
-- =============================================================================
CREATE OR REPLACE FUNCTION nis2.fn_verifica_integrita_profilo(p_profilo_id bigint)
RETURNS boolean
LANGUAGE sql
STABLE
AS $$
    SELECT encode(sha256(convert_to(p.contenuto_csv, 'UTF8')), 'hex') = p.impronta_sha256
      FROM nis2.profilo_acn p
     WHERE p.id = p_profilo_id;
$$;
COMMENT ON FUNCTION nis2.fn_verifica_integrita_profilo(bigint)
    IS 'Ricalcola lo SHA-256 del CSV memorizzato e lo confronta con l''impronta registrata';

-- Genera un nuovo snapshot (BOZZA) e restituisce l'id.
-- Nota: p_anno è integer (e non smallint) perché un letterale come 2026 è di tipo integer
-- e PostgreSQL non applica conversioni implicite integer -> smallint nella risoluzione delle funzioni.
CREATE OR REPLACE FUNCTION nis2.fn_genera_profilo(
    p_organizzazione_id bigint,
    p_tipo              text    DEFAULT 'PROFILO_COMPLETO',
    p_anno              integer DEFAULT NULL,
    p_note              text    DEFAULT NULL)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_anno     smallint;
    v_versione integer;
    v_csv      text;
    v_id       bigint;
BEGIN
    IF p_tipo NOT IN ('PROFILO_COMPLETO', 'AGGIORNAMENTO_ANNUALE', 'CATEGORIZZAZIONE') THEN
        RAISE EXCEPTION USING
            ERRCODE = 'invalid_parameter_value',
            MESSAGE = format('Tipo di comunicazione non previsto: %s', p_tipo);
    END IF;

    -- Blocca l'organizzazione: serializza la numerazione delle versioni
    PERFORM 1 FROM nis2.organizzazione WHERE id = p_organizzazione_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING
            ERRCODE = 'no_data_found',
            MESSAGE = format('Organizzazione %s inesistente', p_organizzazione_id);
    END IF;

    v_anno := coalesce(p_anno, extract(year FROM nis2.fn_data_riferimento())::integer)::smallint;

    SELECT coalesce(max(p.numero_versione), 0) + 1
      INTO v_versione
      FROM nis2.profilo_acn p
     WHERE p.organizzazione_id = p_organizzazione_id
       AND p.tipo_comunicazione = p_tipo
       AND p.anno_riferimento = v_anno;

    v_csv := nis2.fn_contenuto_profilo(p_organizzazione_id, p_tipo);

    INSERT INTO nis2.profilo_acn
        (organizzazione_id, tipo_comunicazione, anno_riferimento, numero_versione, data_riferimento,
         contenuto_csv, impronta_sha256, numero_righe, note, generato_da)
    VALUES
        (p_organizzazione_id, p_tipo, v_anno, v_versione, nis2.fn_data_riferimento(),
         v_csv, encode(sha256(convert_to(v_csv, 'UTF8')), 'hex'),
         nis2.fn_numero_righe_profilo(p_organizzazione_id, p_tipo), p_note, nis2.fn_utente_corrente())
    RETURNING id INTO v_id;

    RETURN v_id;
END;
$$;
COMMENT ON FUNCTION nis2.fn_genera_profilo(bigint, text, integer, text)
    IS 'Genera uno snapshot immutabile (BOZZA) del profilo con impronta SHA-256 e numero di versione progressivo';

-- Valida una bozza: integrità, allineamento ai dati attuali e assenza di controlli bloccanti
CREATE OR REPLACE FUNCTION nis2.fn_valida_profilo(p_profilo_id bigint)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_profilo   nis2.profilo_acn%ROWTYPE;
    v_rif_prec  text;
    v_attuale   text;
    v_bloccanti text;
BEGIN
    SELECT * INTO v_profilo FROM nis2.profilo_acn WHERE id = p_profilo_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'no_data_found', MESSAGE = format('Profilo %s inesistente', p_profilo_id);
    END IF;
    IF v_profilo.stato <> 'BOZZA' THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS004',
            MESSAGE = format('Profilo %s in stato %s: si possono validare solo le bozze', p_profilo_id, v_profilo.stato);
    END IF;
    IF NOT nis2.fn_verifica_integrita_profilo(p_profilo_id) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS009',
            MESSAGE = format('Profilo %s: l''impronta SHA-256 non corrisponde al contenuto', p_profilo_id);
    END IF;

    -- Rigenera il contenuto e ricalcola i controlli alla data di riferimento del profilo,
    -- poi ripristina l'impostazione precedente della sessione.
    v_rif_prec := current_setting('nis2.data_riferimento', true);
    PERFORM set_config('nis2.data_riferimento', to_char(v_profilo.data_riferimento, 'YYYY-MM-DD'), true);

    v_attuale := nis2.fn_contenuto_profilo(v_profilo.organizzazione_id, v_profilo.tipo_comunicazione);

    SELECT string_agg(format('[%s] %s', q.codice_controllo, q.messaggio), '; '
                      ORDER BY q.codice_controllo, q.oggetto)
      INTO v_bloccanti
      FROM nis2.v_controlli_qualita q
     WHERE q.organizzazione_id = v_profilo.organizzazione_id
       AND q.gravita = 'BLOCCANTE';

    PERFORM set_config('nis2.data_riferimento', coalesce(v_rif_prec, ''), true);

    IF v_attuale IS DISTINCT FROM v_profilo.contenuto_csv THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS009',
            MESSAGE = format('Profilo %s non allineato ai dati attuali del registro', p_profilo_id),
            HINT    = 'I dati sono cambiati dopo la generazione: generare una nuova versione con fn_genera_profilo.';
    END IF;
    IF v_bloccanti IS NOT NULL THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS008',
            MESSAGE = format('Profilo %s non validabile: %s', p_profilo_id, v_bloccanti);
    END IF;

    UPDATE nis2.profilo_acn
       SET stato = 'VALIDATO',
           validato_il = now()
     WHERE id = p_profilo_id;
END;
$$;
COMMENT ON FUNCTION nis2.fn_valida_profilo(bigint)
    IS 'Porta una bozza in stato VALIDATO dopo verifica di integrità, allineamento e controlli bloccanti';

-- Registra l'avvenuto invio sulla piattaforma ACN (con gli estremi della ricevuta)
CREATE OR REPLACE FUNCTION nis2.fn_registra_invio(p_profilo_id bigint, p_protocollo text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_stato text;
BEGIN
    SELECT p.stato INTO v_stato FROM nis2.profilo_acn p WHERE p.id = p_profilo_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION USING ERRCODE = 'no_data_found', MESSAGE = format('Profilo %s inesistente', p_profilo_id);
    END IF;
    IF v_stato <> 'VALIDATO' THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS004',
            MESSAGE = format('Profilo %s in stato %s: si possono registrare come inviati solo i profili validati',
                             p_profilo_id, v_stato);
    END IF;
    IF nullif(btrim(p_protocollo), '') IS NULL THEN
        RAISE EXCEPTION USING
            ERRCODE = 'invalid_parameter_value',
            MESSAGE = 'Indicare gli estremi della ricevuta o del protocollo ACN';
    END IF;
    IF NOT nis2.fn_verifica_integrita_profilo(p_profilo_id) THEN
        RAISE EXCEPTION USING
            ERRCODE = 'NS009',
            MESSAGE = format('Profilo %s: l''impronta SHA-256 non corrisponde al contenuto', p_profilo_id);
    END IF;

    UPDATE nis2.profilo_acn
       SET stato = 'INVIATO',
           inviato_il = now(),
           protocollo_acn = p_protocollo
     WHERE id = p_profilo_id;
END;
$$;
COMMENT ON FUNCTION nis2.fn_registra_invio(bigint, text)
    IS 'Registra l''invio ad ACN di un profilo validato; da quel momento il profilo è immutabile';

-- =============================================================================
-- 10. RICOSTRUZIONE STORICA
-- =============================================================================
-- Immagine di un record a un istante passato, ricostruita dallo storico delle modifiche.
-- Restituisce NULL se a quell'istante il record non esisteva (o era già stato cancellato).
CREATE OR REPLACE FUNCTION nis2.fn_stato_alla_data(p_tabella text, p_record_id bigint, p_istante timestamptz)
RETURNS jsonb
LANGUAGE sql
STABLE
AS $$
    SELECT CASE WHEN sm.operazione = 'D' THEN NULL ELSE sm.dati_nuovi END
      FROM nis2.storico_modifiche sm
     WHERE sm.tabella = p_tabella
       AND sm.record_id = p_record_id
       AND sm.istante <= p_istante
     ORDER BY sm.istante DESC, sm.id DESC
     LIMIT 1;
$$;
COMMENT ON FUNCTION nis2.fn_stato_alla_data(text, bigint, timestamptz)
    IS 'Ricostruisce dallo storico l''immagine JSONB di un record a un dato istante';
