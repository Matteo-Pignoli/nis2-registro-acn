-- =============================================================================
-- Registro NIS2 / ACN - modello di script di migrazione
--
-- Convenzione: sql/migrazioni/V<maggiore>.<minore>.<patch>__<descrizione>.sql
--   es. V1.1.0__aggiunta_stati_membri_servizio.sql
-- Ogni migrazione:
--   - è idempotente rispetto al registro nis2.versione_schema (non si riapplica);
--   - gira in un'unica transazione;
--   - registra la propria versione al termine.
-- Per applicarla:  psql -d nis2 -f sql/migrazioni/V1.1.0__....sql
-- =============================================================================
\set ON_ERROR_STOP on
\set versione '1.1.0'

SELECT EXISTS (SELECT 1 FROM nis2.versione_schema WHERE versione = :'versione') AS gia_applicata \gset
\if :gia_applicata
    \echo 'Migrazione' :versione 'già applicata: nessuna operazione'
    \quit
\endif

BEGIN;

-- ... istruzioni DDL/DML della migrazione ...
-- es. ALTER TABLE nis2.servizio ADD COLUMN stati_membri varchar(2)[];
--     COMMENT ON COLUMN nis2.servizio.stati_membri IS 'Stati membri in cui il servizio è erogato';

INSERT INTO nis2.versione_schema (versione, descrizione, script)
VALUES (:'versione', 'Descrizione della migrazione', 'V1.1.0__descrizione.sql');

COMMIT;
