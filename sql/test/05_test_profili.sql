-- =============================================================================
-- Registro NIS2 / ACN - test/05_test_profili.sql
-- Ciclo di vita degli snapshot: generazione, validazione, registrazione dell'invio,
-- immutabilità, integrità (SHA-256) e allineamento ai dati. Incluso da esegui_test.sql.
-- =============================================================================

-- Profilo storico 2025 (generato dal caricamento dei dati alla data del 30/06/2025) ------
SELECT nis2_test.verifica('profili', 'Profilo 2025 dell''Acquedotto inviato, integro e completo',
       (SELECT p.stato = 'INVIATO'
               AND p.data_riferimento = '2025-06-30'
               AND p.protocollo_acn = (SELECT valore FROM nis2_test.parametro WHERE chiave = 'protocollo_2025')
               AND p.numero_righe::text = (SELECT valore FROM nis2_test.atteso
                                            WHERE organizzazione_cf = o.codice_fiscale
                                              AND data_rif = '2025-06-30'
                                              AND metrica = 'righe_profilo')
               AND nis2.fn_verifica_integrita_profilo(p.id)
          FROM nis2.profilo_acn p
          JOIN nis2.organizzazione o ON o.id = p.organizzazione_id
         WHERE p.organizzazione_id = nis2_test.org('acquedotto')
           AND p.anno_riferimento = 2025));

SELECT nis2_test.verifica('profili', 'Lo snapshot 2025 conserva il punto di contatto di allora',
       (SELECT strpos(p.contenuto_csv, 'Roberto Ferri') > 0
               AND strpos(p.contenuto_csv, 'A-OLD') > 0
               AND strpos(nis2.fn_profilo_acn_csv(p.organizzazione_id), 'Roberto Ferri') = 0
               AND strpos(nis2.fn_profilo_acn_csv(p.organizzazione_id), 'Luca Bianchi') > 0
          FROM nis2.profilo_acn p
         WHERE p.organizzazione_id = nis2_test.org('acquedotto')
           AND p.anno_riferimento = 2025));

-- Ciclo completo per CloudNova: BOZZA -> VALIDATO -> INVIATO ----------------------------
SELECT nis2.fn_genera_profilo(nis2_test.org('cloudnova')) AS profilo_b1 \gset

SELECT nis2_test.verifica('profili', 'Generazione: bozza versione 1 con impronta corretta',
       (SELECT p.stato = 'BOZZA'
               AND p.tipo_comunicazione = 'PROFILO_COMPLETO'
               AND p.anno_riferimento = 2026
               AND p.numero_versione = 1
               AND p.data_riferimento = '2026-06-30'
               AND p.impronta_sha256 = encode(sha256(convert_to(p.contenuto_csv, 'UTF8')), 'hex')
               AND p.numero_righe::text = (SELECT valore FROM nis2_test.atteso a
                                            JOIN nis2.organizzazione o ON o.codice_fiscale = a.organizzazione_cf
                                           WHERE o.id = p.organizzazione_id
                                             AND a.data_rif = '2026-06-30'
                                             AND a.metrica = 'righe_profilo')
          FROM nis2.profilo_acn p WHERE p.id = :profilo_b1));

SELECT nis2_test.errore_atteso('profili', 'Invio di una bozza non validata rifiutato',
       format('SELECT nis2.fn_registra_invio(%s, %L)', :profilo_b1, 'ACN-TEST-0001'), 'NS004');

SELECT nis2_test.errore_atteso('profili', 'Transizione diretta BOZZA -> INVIATO rifiutata',
       format('UPDATE nis2.profilo_acn SET stato = %L, validato_il = now(), inviato_il = now() WHERE id = %s',
              'INVIATO', :profilo_b1), 'NS004');

SELECT nis2_test.errore_atteso('profili', 'Contenuto di una bozza non modificabile',
       format('UPDATE nis2.profilo_acn SET contenuto_csv = contenuto_csv || %L WHERE id = %s', 'x', :profilo_b1),
       'NS004');

SELECT nis2.fn_valida_profilo(:profilo_b1);

SELECT nis2_test.verifica('profili', 'Validazione: nessun controllo bloccante per CloudNova',
       (SELECT stato = 'VALIDATO' AND validato_il IS NOT NULL FROM nis2.profilo_acn WHERE id = :profilo_b1));

SELECT nis2_test.errore_atteso('profili', 'Seconda validazione dello stesso profilo rifiutata',
       format('SELECT nis2.fn_valida_profilo(%s)', :profilo_b1), 'NS004');

SELECT nis2_test.errore_atteso('profili', 'Invio senza estremi della ricevuta rifiutato',
       format('SELECT nis2.fn_registra_invio(%s, %L)', :profilo_b1, '   '), '22023');

SELECT nis2.fn_registra_invio(:profilo_b1, 'ACN-NIS-2026-000888');

SELECT nis2_test.verifica('profili', 'Registrazione dell''invio con protocollo',
       (SELECT stato = 'INVIATO' AND inviato_il IS NOT NULL AND protocollo_acn = 'ACN-NIS-2026-000888'
          FROM nis2.profilo_acn WHERE id = :profilo_b1));

-- Nuova versione e rilevazione del disallineamento ----------------------------------
SELECT nis2.fn_genera_profilo(nis2_test.org('cloudnova'), 'PROFILO_COMPLETO', 2026, 'Rettifica') AS profilo_b2 \gset

SELECT nis2_test.verifica('profili', 'Seconda generazione nello stesso anno: versione 2',
       (SELECT numero_versione = 2 FROM nis2.profilo_acn WHERE id = :profilo_b2));

UPDATE nis2.servizio
   SET descrizione = 'Contratti, ordini, attivazioni, assistenza e reportistica ai clienti'
 WHERE id = nis2_test.servizio('B-S04');

SELECT nis2_test.errore_atteso('profili', 'Validazione di una bozza non più allineata ai dati',
       format('SELECT nis2.fn_valida_profilo(%s)', :profilo_b2), 'NS009');

SELECT nis2_test.errore_atteso('profili', 'Cancellazione di una bozza consentita',
       format('DELETE FROM nis2.profilo_acn WHERE id = %s', :profilo_b2), '00000');

-- Controlli bloccanti ----------------------------------------------------------------
SELECT nis2.fn_genera_profilo(nis2_test.org('meccanica')) AS profilo_c1 \gset

SELECT nis2_test.errore_atteso('profili', 'Meccanica Tirrena: validazione bloccata (manca il referente CSIRT)',
       format('SELECT nis2.fn_valida_profilo(%s)', :profilo_c1), 'NS008');

-- Tipi di comunicazione --------------------------------------------------------------
SELECT nis2.fn_genera_profilo(nis2_test.org('acquedotto'), 'CATEGORIZZAZIONE') AS profilo_a_cat \gset

SELECT nis2_test.verifica('profili', 'Comunicazione di categorizzazione: solo l''elenco categorizzato',
       (SELECT p.numero_righe = (SELECT count(*) FROM nis2.v_servizi_erogati
                                  WHERE organizzazione_id = p.organizzazione_id AND incluso_elenco_acn)
               AND left(p.contenuto_csv, 11) = 'Macro-area;'
          FROM nis2.profilo_acn p WHERE p.id = :profilo_a_cat));

SELECT nis2.fn_genera_profilo(nis2_test.org('acquedotto'), 'AGGIORNAMENTO_ANNUALE') AS profilo_a_agg \gset

SELECT nis2_test.verifica('profili', 'Aggiornamento annuale: anagrafica, contatti e risorse Internet',
       (SELECT p.numero_righe = (SELECT count(*) FROM nis2.v_profilo_acn_righe r
                                  WHERE r.organizzazione_id = p.organizzazione_id
                                    AND r.sezione IN ('ANAGRAFICA', 'PUNTO_CONTATTO', 'RISORSA_INTERNET'))
          FROM nis2.profilo_acn p WHERE p.id = :profilo_a_agg));

SELECT nis2_test.errore_atteso('profili', 'Tipo di comunicazione non previsto',
       format('SELECT nis2.fn_genera_profilo(%s, %L)', nis2_test.org('acquedotto'), 'ALTRO'), '22023');

SELECT nis2_test.errore_atteso('profili', 'Organizzazione inesistente',
       'SELECT nis2.fn_genera_profilo(-1)', 'P0002');
