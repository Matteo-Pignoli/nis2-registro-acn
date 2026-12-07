-- =============================================================================
-- Registro NIS2 / ACN - 02_indici.sql
-- Indici secondari a supporto di integrità referenziale e query di profilo.
--
-- Criteri adottati:
--   1. Ogni FK verso una tabella "operativa" ha un indice sulla colonna referenziante,
--      salvo che sia già la colonna iniziale di una PK/UNIQUE (che crea un indice btree).
--      Senza indice, DELETE/UPDATE sulla tabella padre costringono a scansioni sequenziali
--      per verificare ON DELETE RESTRICT / CASCADE.
--   2. Le FK verso tabelle di dominio statiche (livello_criticita, categoria_rilevanza,
--      tipo_asset, ...) NON sono indicizzate: il padre non viene mai cancellato in esercizio
--      e l'indice avrebbe solo costi di scrittura (trade-off documentato).
--   3. Indici composti, parziali e su espressione dove le viste di profilo li sfruttano.
-- =============================================================================

-- Organizzazione / settori --------------------------------------------------------
-- (organizzazione_id è già coperto da ux_orgset_settore)
CREATE INDEX ix_orgset_settore
    ON nis2.organizzazione_settore (settore_codice, sottosettore_codice);

-- Incarichi ------------------------------------------------------------------------
-- Punti di contatto "alla data": filtro per organizzazione e ruolo, poi per periodo
CREATE INDEX ix_incarico_org_ruolo_periodo
    ON nis2.incarico (organizzazione_id, ruolo_codice, data_inizio, data_fine);
-- FK persona_id (ON DELETE RESTRICT)
CREATE INDEX ix_incarico_persona
    ON nis2.incarico (persona_id);

-- Asset ----------------------------------------------------------------------------
-- Estrazione per tipologia (es. spazi IP e domini per l'aggiornamento annuale)
CREATE INDEX ix_asset_org_tipo
    ON nis2.asset (organizzazione_id, tipo_asset_codice);
-- FK responsabile_id (ON DELETE RESTRICT)
CREATE INDEX ix_asset_responsabile
    ON nis2.asset (responsabile_id)
    WHERE responsabile_id IS NOT NULL;
-- Indice parziale su espressione: asset con criticità dichiarata alta o critica (>= 3).
-- L'espressione GREATEST(...) è IMMUTABLE e coincide con quella usata nelle viste.
CREATE INDEX ix_asset_critici_dichiarati
    ON nis2.asset (organizzazione_id, (GREATEST(riservatezza, integrita, disponibilita)))
    WHERE GREATEST(riservatezza, integrita, disponibilita) >= 3;

-- Servizi --------------------------------------------------------------------------
-- Elenco categorizzato ordinato per macro-area
CREATE INDEX ix_servizio_org_macro_area
    ON nis2.servizio (organizzazione_id, macro_area_codice);
-- FK responsabile_id (ON DELETE RESTRICT)
CREATE INDEX ix_servizio_responsabile
    ON nis2.servizio (responsabile_id);

-- Relazioni tra asset e servizi ----------------------------------------------------
-- (servizio_id è già coperto da uq_servizio_asset)
CREATE INDEX ix_servasset_asset
    ON nis2.servizio_asset (asset_id);
-- (asset_id è già coperto da uq_dipendenza_asset); serve la navigazione inversa del grafo
CREATE INDEX ix_dipasset_richiesto
    ON nis2.dipendenza_asset (asset_richiesto_id);

-- Terze parti ----------------------------------------------------------------------
-- Ricerca per ragione sociale indipendente da maiuscole/minuscole
CREATE INDEX ix_fornitore_denominazione
    ON nis2.fornitore (lower(denominazione));
CREATE INDEX ix_contratto_fornitore
    ON nis2.contratto_fornitura (fornitore_id);
-- Contratti in vigore "alla data" per organizzazione
CREATE INDEX ix_contratto_org_periodo
    ON nis2.contratto_fornitura (organizzazione_id, data_inizio, data_fine);
CREATE INDEX ix_contratto_ref_fornitore
    ON nis2.contratto_fornitura (referente_fornitore_id);
CREATE INDEX ix_contratto_ref_interno
    ON nis2.contratto_fornitura (referente_interno_id)
    WHERE referente_interno_id IS NOT NULL;
-- (asset_id è già coperto da uq_asset_fornitura)
CREATE INDEX ix_assetforn_contratto
    ON nis2.asset_fornitura (contratto_id);

-- Profili --------------------------------------------------------------------------
-- Profili ancora in lavorazione (tipicamente pochi): indice parziale
CREATE INDEX ix_profilo_in_lavorazione
    ON nis2.profilo_acn (organizzazione_id, stato)
    WHERE stato <> 'INVIATO';

-- Storico --------------------------------------------------------------------------
-- Ricostruzione della storia di un singolo record (fn_stato_alla_data)
CREATE INDEX ix_storico_record
    ON nis2.storico_modifiche (tabella, record_id, istante);
-- Audit per organizzazione in un intervallo temporale
CREATE INDEX ix_storico_org_istante
    ON nis2.storico_modifiche (organizzazione_id, istante);
-- Tabella append-only con istante crescente: un indice BRIN è molto compatto
-- ed efficace sulle interrogazioni per intervallo di tempo.
CREATE INDEX ix_storico_istante_brin
    ON nis2.storico_modifiche USING brin (istante);
