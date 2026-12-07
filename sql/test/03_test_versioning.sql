-- =============================================================================
-- Registro NIS2 / ACN - test/03_test_versioning.sql
-- Versioning dei record, controllo ottimistico della concorrenza, storico append-only
-- e ricostruzione dello stato a una data. Incluso da esegui_test.sql.
-- =============================================================================

-- Effetti del caricamento dei dati di test ------------------------------------------
SELECT nis2_test.verifica('versioning', 'Aggiornamento del caricamento: SCADA alla versione 2',
       (SELECT versione = 2 FROM nis2.asset WHERE codice = 'A-SCADA'));

SELECT nis2_test.verifica('versioning', 'Storico: modifica della descrizione dello SCADA',
       EXISTS (SELECT 1
                 FROM nis2.storico_modifiche
                WHERE tabella = 'asset'
                  AND record_id = nis2_test.asset('A-SCADA')
                  AND operazione = 'U'
                  AND campi_modificati = ARRAY['descrizione']
                  AND versione = 2
                  AND utente = 'caricamento_dati_test'));

SELECT nis2_test.verifica('versioning', 'Storico: chiusura dell''incarico del punto di contatto uscente',
       EXISTS (SELECT 1
                 FROM nis2.storico_modifiche sm
                 JOIN nis2.incarico i ON i.id = sm.record_id
                WHERE sm.tabella = 'incarico'
                  AND sm.operazione = 'U'
                  AND i.persona_id = nis2_test.persona('Ferri')
                  AND sm.campi_modificati = ARRAY['data_fine']
                  AND sm.dati_precedenti ->> 'data_fine' IS NULL
                  AND sm.dati_nuovi ->> 'data_fine' = '2025-06-30'));

SELECT nis2_test.verifica('versioning', 'Le modifiche del caricamento condividono lo stesso id di transazione',
       (SELECT count(DISTINCT id_transazione) = 1
          FROM nis2.storico_modifiche
         WHERE utente = 'caricamento_dati_test'));

SELECT nis2_test.verifica('versioning', 'Lo storico dei profili non duplica il contenuto CSV',
       NOT EXISTS (SELECT 1
                     FROM nis2.storico_modifiche
                    WHERE tabella = 'profilo_acn'
                      AND (dati_nuovi ? 'contenuto_csv' OR dati_precedenti ? 'contenuto_csv')));

-- Nuova versione a ogni modifica effettiva --------------------------------------------
SELECT count(*) AS storico_web_prima
  FROM nis2.storico_modifiche
 WHERE tabella = 'asset' AND record_id = nis2_test.asset('A-WEB') \gset

UPDATE nis2.asset
   SET descrizione = 'Portale web per pratiche, pagamenti e segnalazioni'
 WHERE id = nis2_test.asset('A-WEB');

SELECT nis2_test.verifica('versioning', 'Modifica effettiva: versione incrementata e autore registrato',
       (SELECT versione = 2 AND modificato_da = 'test_automatici'
          FROM nis2.asset WHERE id = nis2_test.asset('A-WEB')));

SELECT nis2_test.verifica('versioning', 'Modifica effettiva: riga di storico con immagine prima/dopo',
       EXISTS (SELECT 1
                 FROM nis2.storico_modifiche
                WHERE tabella = 'asset'
                  AND record_id = nis2_test.asset('A-WEB')
                  AND operazione = 'U'
                  AND organizzazione_id = nis2_test.org('acquedotto')
                  AND dati_precedenti ->> 'descrizione' = 'Sportello online per pratiche e pagamenti'
                  AND dati_nuovi ->> 'descrizione' = 'Portale web per pratiche, pagamenti e segnalazioni'));

-- Modifiche prive di effetto: nessuna nuova versione, nessuna riga di storico ----------
UPDATE nis2.asset SET descrizione = descrizione WHERE id = nis2_test.asset('A-WEB');

-- Tentativo di alterare i metadati di audit: ignorato
UPDATE nis2.asset SET creato_il = '2000-01-01', modificato_da = 'intruso' WHERE id = nis2_test.asset('A-WEB');

SELECT nis2_test.verifica('versioning', 'Modifica senza effetto e metadati non falsificabili',
       (SELECT versione = 2 AND creato_il > '2000-01-01' AND modificato_da = 'test_automatici'
          FROM nis2.asset WHERE id = nis2_test.asset('A-WEB')));

SELECT nis2_test.verifica('versioning', 'Una sola riga di storico per le tre istruzioni UPDATE',
       (SELECT count(*) = :storico_web_prima + 1
          FROM nis2.storico_modifiche
         WHERE tabella = 'asset' AND record_id = nis2_test.asset('A-WEB')));

-- Controllo ottimistico della concorrenza -------------------------------------------
-- L'applicazione include nella SET la versione letta: se nel frattempo il record è
-- cambiato, la modifica è rifiutata con NS007.
SELECT nis2_test.errore_atteso('versioning', 'Modifica con versione obsoleta rifiutata', $q$
    UPDATE nis2.asset SET descrizione = 'modifica concorrente', versione = 1 WHERE id = nis2_test.asset('A-WEB')
$q$, 'NS007');

UPDATE nis2.asset SET descrizione = 'Portale web clienti', versione = 2 WHERE id = nis2_test.asset('A-WEB');

SELECT nis2_test.verifica('versioning', 'Modifica con versione aggiornata accettata',
       (SELECT versione = 3 FROM nis2.asset WHERE id = nis2_test.asset('A-WEB')));

-- Storico delle anagrafiche condivise e delle tabelle associative ---------------------
UPDATE nis2.persona SET telefono = '+39 0746 000199' WHERE id = nis2_test.persona('Conti');

SELECT nis2_test.verifica('versioning', 'Persona: storico senza organizzazione (anagrafica condivisa)',
       EXISTS (SELECT 1
                 FROM nis2.storico_modifiche
                WHERE tabella = 'persona'
                  AND record_id = nis2_test.persona('Conti')
                  AND operazione = 'U'
                  AND organizzazione_id IS NULL
                  AND campi_modificati = ARRAY['telefono']));

SELECT id AS servasset_id
  FROM nis2.servizio_asset
 WHERE servizio_id = nis2_test.servizio('A-S09') AND asset_id = nis2_test.asset('A-WEB') \gset

DELETE FROM nis2.servizio_asset WHERE id = :servasset_id;

SELECT nis2_test.verifica('versioning', 'Cancellazione da tabella associativa: organizzazione ricavata',
       EXISTS (SELECT 1
                 FROM nis2.storico_modifiche
                WHERE tabella = 'servizio_asset'
                  AND record_id = :servasset_id
                  AND operazione = 'D'
                  AND dati_nuovi IS NULL
                  AND organizzazione_id = nis2_test.org('acquedotto')));

-- Ricostruzione dello stato a una data ------------------------------------------------
SELECT nis2_test.verifica('versioning', 'Stato dello SCADA ricostruito all''istante del caricamento',
       nis2.fn_stato_alla_data('asset', nis2_test.asset('A-SCADA'),
           (SELECT istante FROM nis2.storico_modifiche
             WHERE tabella = 'asset' AND record_id = nis2_test.asset('A-SCADA') AND operazione = 'I'))
       ->> 'descrizione' = 'Supervisione e comando degli impianti di captazione, potabilizzazione e distribuzione');

SELECT nis2_test.verifica('versioning', 'Stato attuale dello SCADA coerente con la tabella',
       nis2.fn_stato_alla_data('asset', nis2_test.asset('A-SCADA'), clock_timestamp()) ->> 'descrizione'
       = (SELECT descrizione FROM nis2.asset WHERE codice = 'A-SCADA'));

SELECT nis2_test.verifica('versioning', 'Record inesistente prima della creazione',
       nis2.fn_stato_alla_data('asset', nis2_test.asset('A-SCADA'), '2000-01-01') IS NULL);

SELECT nis2_test.verifica('versioning', 'Record cancellato: nessuno stato dopo la cancellazione',
       nis2.fn_stato_alla_data('servizio_asset', :servasset_id, clock_timestamp()) IS NULL);
