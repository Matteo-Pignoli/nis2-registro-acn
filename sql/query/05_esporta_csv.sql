-- =============================================================================
-- Registro NIS2 / ACN - query/05_esporta_csv.sql
-- ESPORTAZIONE DEI DOCUMENTI CSV PER IL PROFILO ACN
--
--   psql -d nis2 -v cf=09900110018 -v dir=/tmp/export -f sql/query/05_esporta_csv.sql
--
-- Produce nella cartella :dir (default: cartella corrente)
--   profilo_acn_<cf>.csv            documento unico del profilo (fn_profilo_acn_csv)
--   elenco_categorizzato_<cf>.csv   elenco art. 30 con le intestazioni ACN
--   asset_critici_<cf>.csv, servizi_<cf>.csv, terze_parti_<cf>.csv, punti_contatto_<cf>.csv
-- Richiede psql >= 12 (formato di output csv).
-- Nota: \copy non espande le variabili psql, per questo si usa \o con \pset format csv.
-- =============================================================================
\ir 00_parametri.sql

\if :{?dir}
\else
    \set dir .
\endif

-- 1. Documenti prodotti dalle funzioni SQL (RFC 4180, CRLF, separatore ';') -------------
--    In modalità "unaligned" psql aggiunge un a capo finale: si rimuove l'ultimo
--    carattere (LF) del documento così che il file termini esattamente con CRLF.
\pset format unaligned
\pset tuples_only on

\set f :dir '/profilo_acn_' :cf '.csv'
\o :f
SELECT left(nis2.fn_profilo_acn_csv(o.id), -1) FROM nis2.organizzazione o WHERE o.codice_fiscale = :'cf';
\o
\echo 'Creato' :f

\set f :dir '/elenco_categorizzato_' :cf '.csv'
\o :f
SELECT left(nis2.fn_elenco_categorizzato_csv(o.id), -1) FROM nis2.organizzazione o WHERE o.codice_fiscale = :'cf';
\o
\echo 'Creato' :f

-- 2. Estrazioni tabellari (formato csv di psql, con intestazione) ---------------------
\pset tuples_only off
\pset format csv
\pset csv_fieldsep ';'

\set f :dir '/asset_critici_' :cf '.csv'
\o :f
SELECT codice, denominazione, tipo_asset, riferimento_fncs, criticita, origine_criticita,
       responsabile, responsabile_email, servizi_supportati, fornitori
  FROM nis2.v_asset_critici
 WHERE organizzazione_cf = :'cf'
 ORDER BY criticita_effettiva DESC, codice;
\o
\echo 'Creato' :f

\set f :dir '/servizi_' :cf '.csv'
\o :f
SELECT macro_area, codice, denominazione, descrizione, categoria_preassegnata, categoria_attribuita,
       motivazione_scostamento, ambito, responsabile, rto_ore, rpo_ore
  FROM nis2.v_servizi_erogati
 WHERE organizzazione_cf = :'cf' AND incluso_elenco_acn
 ORDER BY macro_area_ordine, codice;
\o
\echo 'Creato' :f

\set f :dir '/terze_parti_' :cf '.csv'
\o :f
SELECT fornitore, identificativo_fiscale, paese, contratto_codice, oggetto, tipo_fornitura,
       criticita_denominazione AS criticita, clausole_sicurezza, certificazione_iso27001,
       localizzazione_dati, referente_fornitore, referente_fornitore_email, referente_fornitore_telefono,
       asset_forniti, servizi_impattati, data_inizio, data_fine
  FROM nis2.v_dipendenze_terze_parti
 WHERE organizzazione_cf = :'cf'
 ORDER BY criticita DESC, fornitore, contratto_codice;
\o
\echo 'Creato' :f

\set f :dir '/punti_contatto_' :cf '.csv'
\o :f
SELECT ruolo, nome, cognome, qualifica, email, pec, telefono, data_inizio, data_fine
  FROM nis2.v_punti_contatto
 WHERE organizzazione_cf = :'cf'
 ORDER BY ruolo_ordine, cognome;
\o
\echo 'Creato' :f

\pset format aligned
