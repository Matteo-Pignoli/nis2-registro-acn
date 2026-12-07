-- =============================================================================
-- Registro NIS2 / ACN - query/00_parametri.sql
-- Parametri comuni alle query di esempio (inclusi con \ir da ciascuno script).
--
--   psql -d nis2 -v cf=09900110018 -v data_rif=2026-06-30 -f sql/query/01_asset_critici.sql
--
-- cf        codice fiscale dell'organizzazione (default: Acquedotto Sabino del dataset di test)
-- data_rif  data "alla quale" estrarre i dati (default: data odierna)
-- =============================================================================
\set ON_ERROR_STOP on
\pset pager off
\pset null '-'

\if :{?cf}
\else
    \set cf 09900110018
\endif

\if :{?data_rif}
    SELECT set_config('nis2.data_riferimento', :'data_rif', false);
\else
    SELECT set_config('nis2.data_riferimento', to_char(current_date, 'YYYY-MM-DD'), false);
\endif

SELECT o.denominazione AS organizzazione,
       o.codice_fiscale,
       nis2.fn_modello_organizzazione(o.id) AS modello_categorizzazione,
       nis2.fn_data_riferimento() AS data_riferimento
  FROM nis2.organizzazione o
 WHERE o.codice_fiscale = :'cf';
