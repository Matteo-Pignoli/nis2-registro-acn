-- =============================================================================
-- Registro NIS2 / ACN - query/03_dipendenze_terze_parti.sql
-- DIPENDENZE DA TERZE PARTI (catena di approvvigionamento, GV.SC-04 / ID.AM-04)
-- Forniture in vigore alla data, con referenti, asset forniti e servizi impattati
-- direttamente o indirettamente (attraverso il grafo delle dipendenze tra asset).
-- =============================================================================
\ir 00_parametri.sql

\echo '--- A) Forniture in vigore (vista nis2.v_dipendenze_terze_parti)'
SELECT dt.fornitore,
       dt.paese,
       dt.contratto_codice,
       dt.tipo_fornitura,
       dt.criticita_denominazione AS criticita,
       CASE WHEN dt.clausole_sicurezza THEN 'sì' ELSE 'no' END AS clausole,
       CASE WHEN dt.certificazione_iso27001 THEN 'sì' ELSE 'no' END AS iso27001,
       dt.localizzazione_dati AS dati_in,
       dt.referente_fornitore,
       dt.referente_fornitore_email,
       dt.asset_forniti,
       dt.numero_asset_impattati AS asset_imp,
       dt.servizi_impattati
  FROM nis2.v_dipendenze_terze_parti dt
 WHERE dt.organizzazione_cf = :'cf'
 ORDER BY dt.criticita DESC, dt.fornitore, dt.contratto_codice;

\echo '--- B) Concentrazione: servizi che dipendono da ciascun fornitore'
SELECT dt.fornitore,
       count(*)                   AS contratti,
       max(dt.criticita)          AS criticita_massima,
       string_agg(dt.servizi_impattati, ' | ' ORDER BY dt.contratto_codice) AS servizi_impattati
  FROM nis2.v_dipendenze_terze_parti dt
 WHERE dt.organizzazione_cf = :'cf'
 GROUP BY dt.fornitore
 ORDER BY criticita_massima DESC, dt.fornitore;

\echo '--- C) Query autonoma: forniture critiche senza clausole di sicurezza o con dati extra SEE'
SELECT f.denominazione AS fornitore,
       c.codice,
       c.oggetto,
       c.criticita,
       c.clausole_sicurezza,
       c.localizzazione_dati
  FROM nis2.contratto_fornitura c
  JOIN nis2.organizzazione o ON o.id = c.organizzazione_id
  JOIN nis2.fornitore f      ON f.id = c.fornitore_id
 WHERE o.codice_fiscale = :'cf'
   AND c.data_inizio <= nis2.fn_data_riferimento()
   AND (c.data_fine IS NULL OR c.data_fine >= nis2.fn_data_riferimento())
   AND ((c.criticita >= 3 AND NOT c.clausole_sicurezza)
        OR (c.localizzazione_dati IS NOT NULL AND NOT nis2.fn_paese_see(c.localizzazione_dati)))
 ORDER BY c.criticita DESC, f.denominazione;
