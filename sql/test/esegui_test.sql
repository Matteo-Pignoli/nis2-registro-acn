-- =============================================================================
-- Registro NIS2 / ACN - test/esegui_test.sql
-- Esecuzione automatica dei test su un database con schema e dataset caricati.
--
--   psql -d <database> -f sql/test/esegui_test.sql
--
-- Tutti i test girano in UNA transazione che al termine viene annullata (ROLLBACK):
-- il database non viene modificato. In caso di test falliti lo script termina con
-- errore (codice di uscita di psql diverso da 0), quindi è utilizzabile in CI.
-- =============================================================================
\set ON_ERROR_STOP on
\pset pager off
\pset footer off

BEGIN;

-- Data di riferimento fissa: i risultati non dipendono dal giorno di esecuzione
SET LOCAL nis2.data_riferimento = '2026-06-30';
SET LOCAL nis2.utente = 'test_automatici';

CREATE SCHEMA nis2_test;

-- Registro degli esiti --------------------------------------------------------------
CREATE TABLE nis2_test.esito (
    n          serial  PRIMARY KEY,
    gruppo     text    NOT NULL,
    test       text    NOT NULL,
    superato   boolean NOT NULL,
    dettaglio  text
);

-- Asserzione generica
CREATE FUNCTION nis2_test.verifica(p_gruppo text, p_test text, p_condizione boolean, p_dettaglio text DEFAULT NULL)
RETURNS void
LANGUAGE sql
AS $$
    INSERT INTO nis2_test.esito (gruppo, test, superato, dettaglio)
    VALUES (p_gruppo, p_test, coalesce(p_condizione, false), p_dettaglio);
$$;

-- Asserzione su errore atteso: esegue l'istruzione in una sotto-transazione e confronta
-- lo SQLSTATE ottenuto con quello atteso ('00000' = nessun errore atteso).
-- Gli effetti sono SEMPRE annullati (anche in caso di successo, sollevando l'errore
-- fittizio NS000): ogni test è isolato e non altera i dati usati dai test successivi.
CREATE FUNCTION nis2_test.errore_atteso(p_gruppo text, p_test text, p_sql text, p_sqlstate text)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    v_stato     text;
    v_messaggio text;
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE EXCEPTION USING ERRCODE = 'NS000', MESSAGE = 'annullamento degli effetti del test';
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_stato = RETURNED_SQLSTATE, v_messaggio = MESSAGE_TEXT;
    END;
    IF v_stato = 'NS000' THEN
        v_stato := '00000';
        v_messaggio := '';
    END IF;
    PERFORM nis2_test.verifica(p_gruppo, p_test, v_stato = p_sqlstate,
                               format('atteso %s, ottenuto %s %s', p_sqlstate, v_stato, v_messaggio));
END;
$$;

-- Valori attesi calcolati dal generatore Python (crea nis2_test.atteso e nis2_test.parametro)
\ir 01_valori_attesi.sql

-- Funzioni di appoggio per risolvere le chiavi naturali del dataset -----------------------
CREATE FUNCTION nis2_test.org(p_nome text) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT o.id FROM nis2.organizzazione o
     WHERE o.codice_fiscale = (SELECT valore FROM nis2_test.parametro WHERE chiave = 'cf_' || p_nome);
$$;
CREATE FUNCTION nis2_test.asset(p_codice text) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT id FROM nis2.asset WHERE codice = p_codice;
$$;
CREATE FUNCTION nis2_test.servizio(p_codice text) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT id FROM nis2.servizio WHERE codice = p_codice;
$$;
CREATE FUNCTION nis2_test.contratto(p_codice text) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT id FROM nis2.contratto_fornitura WHERE codice = p_codice;
$$;
CREATE FUNCTION nis2_test.persona(p_cognome text) RETURNS bigint LANGUAGE sql STABLE AS $$
    SELECT id FROM nis2.persona WHERE cognome = p_cognome;
$$;

-- Ordine: prima i test che non modificano i dati (i vincoli annullano i propri effetti),
-- poi quelli che li modificano deliberatamente (versioning, profili).
\echo '== Vincoli di integrità'
\ir 02_test_vincoli.sql
\echo '== Viste di profilo e CSV (confronto con i valori attesi)'
\ir 04_test_viste_csv.sql
\echo '== Versioning e storico'
\ir 03_test_versioning.sql
\echo '== Snapshot dei profili ACN'
\ir 05_test_profili.sql

-- Riepilogo -------------------------------------------------------------------------
\echo
\echo '== Riepilogo'
SELECT gruppo,
       count(*)                               AS test,
       count(*) FILTER (WHERE superato)       AS superati,
       count(*) FILTER (WHERE NOT superato)   AS falliti
  FROM nis2_test.esito
 GROUP BY gruppo
 ORDER BY min(n);

\echo '== Test falliti (nessuna riga = tutto superato)'
SELECT n, gruppo, test, dettaglio
  FROM nis2_test.esito
 WHERE NOT superato
 ORDER BY n;

DO $$
DECLARE
    v_falliti integer;
    v_totale  integer;
BEGIN
    SELECT count(*) FILTER (WHERE NOT superato), count(*) INTO v_falliti, v_totale FROM nis2_test.esito;
    IF v_falliti > 0 THEN
        RAISE EXCEPTION '% test falliti su %', v_falliti, v_totale;
    END IF;
    RAISE NOTICE 'Tutti i % test superati', v_totale;
END;
$$;

ROLLBACK;
