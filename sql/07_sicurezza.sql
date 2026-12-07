-- =============================================================================
-- Registro NIS2 / ACN - 07_sicurezza.sql
-- Ruoli applicativi con privilegi minimi e separazione dei compiti.
--
--   nis2_lettura       consultazione di registro, viste e documenti CSV
--   nis2_redazione     aggiornamento del registro e generazione delle bozze di profilo
--   nis2_approvazione  validazione dei profili e registrazione dell'invio ad ACN
--   nis2_audit         consultazione dello storico delle modifiche e dei profili
--
-- Sono ruoli di gruppo (NOLOGIN): gli utenti reali ne ereditano i privilegi, es.
--   CREATE ROLE mario LOGIN PASSWORD '...' IN ROLE nis2_redazione;
-- Nessun ruolo applicativo può scrivere direttamente su storico_modifiche o profilo_acn:
-- vi si accede solo tramite trigger e funzioni SECURITY DEFINER, che applicano le regole.
-- =============================================================================

DO $$
DECLARE
    v_ruolo text;
BEGIN
    FOREACH v_ruolo IN ARRAY ARRAY['nis2_lettura', 'nis2_redazione', 'nis2_approvazione', 'nis2_audit'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = v_ruolo) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', v_ruolo);
        END IF;
    END LOOP;
END;
$$;

-- Chi redige o approva deve anche poter consultare
GRANT nis2_lettura TO nis2_redazione;
GRANT nis2_lettura TO nis2_approvazione;

-- Schema ---------------------------------------------------------------------------
REVOKE ALL ON SCHEMA nis2 FROM PUBLIC;
GRANT USAGE ON SCHEMA nis2 TO nis2_lettura, nis2_audit;

-- Lettura: tabelle e viste, escluso lo storico (dati di audit riservati) -------------
GRANT SELECT ON ALL TABLES IN SCHEMA nis2 TO nis2_lettura;
REVOKE SELECT ON nis2.storico_modifiche FROM nis2_lettura;

-- Redazione: solo le tabelle del registro (le tabelle di dominio restano dell'amministratore)
GRANT INSERT, UPDATE, DELETE ON
    nis2.organizzazione, nis2.organizzazione_settore, nis2.persona, nis2.incarico,
    nis2.asset, nis2.servizio, nis2.servizio_asset, nis2.dipendenza_asset,
    nis2.fornitore, nis2.contratto_fornitura, nis2.asset_fornitura
TO nis2_redazione;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA nis2 TO nis2_redazione;

-- Audit ------------------------------------------------------------------------------
GRANT SELECT ON nis2.storico_modifiche, nis2.profilo_acn, nis2.organizzazione TO nis2_audit;

-- Funzioni ---------------------------------------------------------------------------
-- Per impostazione predefinita PostgreSQL concede EXECUTE a PUBLIC: lo si revoca e si
-- concede in modo esplicito. Le funzioni del ciclo di vita dei profili sono SECURITY
-- DEFINER e quindi riservate ai ruoli che ne hanno titolo.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA nis2 FROM PUBLIC;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA nis2 TO nis2_lettura, nis2_audit;
REVOKE EXECUTE ON FUNCTION nis2.fn_genera_profilo(bigint, text, integer, text) FROM nis2_lettura, nis2_audit;
REVOKE EXECUTE ON FUNCTION nis2.fn_valida_profilo(bigint)                      FROM nis2_lettura, nis2_audit;
REVOKE EXECUTE ON FUNCTION nis2.fn_registra_invio(bigint, text)                FROM nis2_lettura, nis2_audit;
REVOKE EXECUTE ON FUNCTION nis2.fn_trg_storico()                               FROM nis2_lettura, nis2_audit;

GRANT EXECUTE ON FUNCTION nis2.fn_genera_profilo(bigint, text, integer, text) TO nis2_redazione;
GRANT EXECUTE ON FUNCTION nis2.fn_valida_profilo(bigint)                      TO nis2_approvazione;
GRANT EXECUTE ON FUNCTION nis2.fn_registra_invio(bigint, text)                TO nis2_approvazione;
