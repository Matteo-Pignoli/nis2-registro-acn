-- =============================================================================
-- Registro NIS2 / ACN - 99_disinstalla.sql
-- ATTENZIONE: elimina lo schema nis2 e TUTTI i dati, storico compreso.
-- I ruoli applicativi (cluster-wide) sono eliminati solo con -v elimina_ruoli=1.
--
--   psql -d nis2 -f sql/99_disinstalla.sql
-- =============================================================================
\set ON_ERROR_STOP on
DROP SCHEMA IF EXISTS nis2 CASCADE;

\if :{?elimina_ruoli}
    DROP ROLE IF EXISTS nis2_redazione;
    DROP ROLE IF EXISTS nis2_approvazione;
    DROP ROLE IF EXISTS nis2_audit;
    DROP ROLE IF EXISTS nis2_lettura;
\endif
