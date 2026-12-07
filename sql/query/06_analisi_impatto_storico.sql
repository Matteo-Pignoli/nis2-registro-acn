-- =============================================================================
-- Registro NIS2 / ACN - query/06_analisi_impatto_storico.sql
-- Query di analisi a supporto della gestione del rischio e dell'accountability:
--   A. analisi d'impatto dell'indisponibilità di un fornitore
--   B. controlli di qualità prima dell'invio
--   C. confronto dei punti di contatto tra due date
--   D. ultime modifiche registrate nello storico
--   E. profili generati, stato e verifica di integrità
--
--   psql -d nis2 -v cf=09900110018 -v fornitore='TeleRete Italia S.p.A.' -f ...
-- =============================================================================
\ir 00_parametri.sql

\if :{?fornitore}
\else
    \set fornitore 'TeleRete Italia S.p.A.'
\endif

\echo '--- A) Se il fornitore' :fornitore 'diventasse indisponibile: servizi impattati'
WITH RECURSIVE
colpiti(asset_id, percorso) AS (
    -- asset forniti direttamente dal fornitore con contratti in vigore
    SELECT af.asset_id, ARRAY[a.codice::text]
      FROM nis2.asset_fornitura af
      JOIN nis2.contratto_fornitura c ON c.id = af.contratto_id
      JOIN nis2.fornitore f           ON f.id = c.fornitore_id
      JOIN nis2.organizzazione o      ON o.id = c.organizzazione_id
      JOIN nis2.asset a               ON a.id = af.asset_id
     WHERE o.codice_fiscale = :'cf'
       AND f.denominazione = :'fornitore'
       AND c.data_inizio <= nis2.fn_data_riferimento()
       AND (c.data_fine IS NULL OR c.data_fine >= nis2.fn_data_riferimento())
    UNION ALL
    -- asset che dipendono (transitivamente) da quelli colpiti; il percorso evita i cicli
    SELECT d.asset_id, cl.percorso || a.codice::text
      FROM colpiti cl
      JOIN nis2.dipendenza_asset d ON d.asset_richiesto_id = cl.asset_id
      JOIN nis2.asset a            ON a.id = d.asset_id
     WHERE a.codice::text <> ALL (cl.percorso)
)
SELECT s.codice,
       s.denominazione,
       cr.denominazione                                         AS categoria,
       s.rto_ore,
       string_agg(DISTINCT array_to_string(cl.percorso, ' <- '), ' | ') AS catene_di_dipendenza
  FROM colpiti cl
  JOIN nis2.servizio_asset sa       ON sa.asset_id = cl.asset_id
  JOIN nis2.servizio s              ON s.id = sa.servizio_id AND s.stato <> 'CESSATO'
  JOIN nis2.categoria_rilevanza cr  ON cr.codice = s.categoria_codice
 GROUP BY s.codice, s.denominazione, cr.denominazione, cr.livello, s.rto_ore
 ORDER BY cr.livello DESC, s.rto_ore NULLS LAST, s.codice;

\echo '--- B) Controlli di qualità (BLOCCANTE impedisce la validazione del profilo)'
SELECT q.gravita, q.codice_controllo, q.oggetto, q.messaggio
  FROM nis2.v_controlli_qualita q
  JOIN nis2.organizzazione o ON o.id = q.organizzazione_id
 WHERE o.codice_fiscale = :'cf'
 ORDER BY q.gravita DESC, q.codice_controllo, q.oggetto;

\echo '--- C) Punti di contatto al 30/06/2025 e oggi'
SELECT r.denominazione AS ruolo,
       max(p.nome || ' ' || p.cognome) FILTER (WHERE i.data_inizio <= DATE '2025-06-30'
                                                 AND (i.data_fine IS NULL OR i.data_fine >= DATE '2025-06-30')) AS al_30_06_2025,
       max(p.nome || ' ' || p.cognome) FILTER (WHERE i.data_inizio <= current_date
                                                 AND (i.data_fine IS NULL OR i.data_fine >= current_date))       AS oggi
  FROM nis2.incarico i
  JOIN nis2.organizzazione o ON o.id = i.organizzazione_id
  JOIN nis2.ruolo r          ON r.codice = i.ruolo_codice
  JOIN nis2.persona p        ON p.id = i.persona_id
 WHERE o.codice_fiscale = :'cf'
 GROUP BY r.denominazione, r.ordine
 ORDER BY r.ordine;

\echo '--- D) Ultime 20 modifiche registrate per l''organizzazione'
SELECT to_char(sm.istante, 'YYYY-MM-DD HH24:MI:SS') AS istante,
       sm.tabella,
       sm.operazione,
       sm.record_id,
       sm.versione,
       array_to_string(sm.campi_modificati, ', ')  AS campi_modificati,
       sm.utente
  FROM nis2.storico_modifiche sm
  JOIN nis2.organizzazione o ON o.id = sm.organizzazione_id
 WHERE o.codice_fiscale = :'cf'
 ORDER BY sm.istante DESC, sm.id DESC
 LIMIT 20;

\echo '--- E) Profili generati e verifica di integrità (SHA-256)'
SELECT p.anno_riferimento AS anno,
       p.tipo_comunicazione,
       p.numero_versione AS versione,
       p.stato,
       p.data_riferimento,
       p.numero_righe,
       left(p.impronta_sha256, 16) || '...' AS impronta,
       CASE WHEN nis2.fn_verifica_integrita_profilo(p.id) THEN 'integro' ELSE 'ALTERATO' END AS integrita,
       p.protocollo_acn
  FROM nis2.profilo_acn p
  JOIN nis2.organizzazione o ON o.id = p.organizzazione_id
 WHERE o.codice_fiscale = :'cf'
 ORDER BY p.anno_riferimento DESC, p.tipo_comunicazione, p.numero_versione DESC;
