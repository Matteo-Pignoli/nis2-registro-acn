-- =============================================================================
-- Registro NIS2 / ACN - 00_installa.sql
-- Installazione completa dello schema in un'unica transazione (tutto o niente).
--
--   psql -d nis2 -f sql/00_installa.sql                     solo schema e domini
--   psql -d nis2 -v dati_test=1 -f sql/00_installa.sql      anche il dataset simulato
--
-- Requisiti: PostgreSQL >= 14, estensione btree_gist (pacchetto contrib), utente con
-- privilegi CREATE sul database e CREATEROLE (per i ruoli applicativi).
-- =============================================================================
\set ON_ERROR_STOP on
\pset pager off
SET client_min_messages = warning;

\echo '>> Installazione registro NIS2 / ACN - versione 1.0.0'
BEGIN;
\ir 01_schema.sql
\ir 02_indici.sql
\ir 03_trigger.sql
\ir 04_viste_funzioni.sql
\ir 05_seed_domini.sql
\ir 07_sicurezza.sql

INSERT INTO nis2.versione_schema (versione, descrizione, script)
VALUES ('1.0.0',
        'Prima release: schema, indici, trigger di versioning e storico, viste di profilo, CSV, domini, ruoli',
        '00_installa.sql');
COMMIT;
\echo '>> Schema installato'

\if :{?dati_test}
    \echo '>> Caricamento del dataset simulato'
    \ir 06_dati_test.sql
    \echo '>> Dataset caricato'
\endif

SELECT versione, descrizione, applicata_il FROM nis2.versione_schema ORDER BY applicata_il;
