-- =============================================================================
-- Registro NIS2 / ACN - test/02_test_vincoli.sql
-- Ogni test tenta un'operazione non ammessa e verifica lo SQLSTATE restituito.
--   23503 foreign_key_violation   23505 unique_violation   23514 check_violation
--   23P01 exclusion_violation     NSxxx errori applicativi (vedi 03_trigger.sql)
-- Incluso da esegui_test.sql (richiede lo schema nis2_test).
-- =============================================================================

-- Responsabilità e punti di contatto ------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V01 secondo punto di contatto nello stesso periodo', $q$
    INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio)
    VALUES (nis2_test.org('acquedotto'), nis2_test.persona('Neri'), 'PDC', '2026-01-01')
$q$, '23P01');

SELECT nis2_test.errore_atteso('vincoli', 'V02 punto di contatto e sostituto coincidenti', $q$
    INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio)
    VALUES (nis2_test.org('meccanica'), nis2_test.persona('Lombardi'), 'SPDC', '2026-01-01')
$q$, '23P01');

SELECT nis2_test.errore_atteso('vincoli', 'V03 stesso incarico duplicato nel periodo', $q$
    INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio)
    VALUES (nis2_test.org('acquedotto'), nis2_test.persona('Neri'), 'RESP_SIC', '2026-01-01')
$q$, '23P01');

SELECT nis2_test.errore_atteso('vincoli', 'V04 incarico con fine precedente all''inizio', $q$
    INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio, data_fine)
    VALUES (nis2_test.org('acquedotto'), nis2_test.persona('Conti'), 'ORG_AMM', '2026-01-01', '2025-01-01')
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V05 avvicendamento corretto del sostituto (nessun errore)', $q$
    UPDATE nis2.incarico SET data_fine = '2026-03-31'
     WHERE organizzazione_id = nis2_test.org('cloudnova') AND ruolo_codice = 'SPDC';
    INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio)
    VALUES (nis2_test.org('cloudnova'), nis2_test.persona('Moretti'), 'SPDC', '2026-04-01')
$q$, '00000');

-- Anagrafiche ------------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V06 sottosettore non appartenente al settore', $q$
    INSERT INTO nis2.organizzazione_settore (organizzazione_id, settore_codice, sottosettore_codice)
    VALUES (nis2_test.org('meccanica'), 'ENERGIA', 'FB_MACCH')
$q$, '23503');

SELECT nis2_test.errore_atteso('vincoli', 'V07 secondo settore principale', $q$
    INSERT INTO nis2.organizzazione_settore (organizzazione_id, settore_codice, principale)
    VALUES (nis2_test.org('acquedotto'), 'SANITA', true)
$q$, '23505');

SELECT nis2_test.errore_atteso('vincoli', 'V08 email sintatticamente non valida', $q$
    INSERT INTO nis2.persona (nome, cognome, email) VALUES ('Test', 'Email', 'non-una-email')
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V09 email duplicata (maiuscole/minuscole)', $q$
    INSERT INTO nis2.persona (nome, cognome, email) VALUES ('Maria', 'Rossi', 'MARIA.ROSSI@acquedotto-sabino.example')
$q$, '23505');

SELECT nis2_test.errore_atteso('vincoli', 'V10 codice fiscale persona malformato', $q$
    INSERT INTO nis2.persona (nome, cognome, email, codice_fiscale) VALUES ('Test', 'Cf', 'test.cf@example.example', 'ABC123')
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V11 codice fiscale organizzazione malformato', $q$
    INSERT INTO nis2.organizzazione (codice_fiscale, denominazione, tipo_soggetto, dimensione,
        indirizzo_sede_legale, cap, comune, provincia, domicilio_digitale)
    VALUES ('12345', 'Test S.r.l.', 'IMPORTANTE', 'PICCOLA', 'Via Test 1', '00100', 'Roma', 'RM', 'test@pec.test.example')
$q$, '23514');

-- Asset ------------------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V12 asset critico senza responsabile', $q$
    INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, tipo_asset_codice, riservatezza, integrita, disponibilita)
    VALUES (nis2_test.org('acquedotto'), 'A-TEST', 'Asset di prova', 'HW', 1, 3, 1)
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V13 asset dismesso senza data di dismissione', $q$
    INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, tipo_asset_codice, riservatezza, integrita, disponibilita, stato)
    VALUES (nis2_test.org('acquedotto'), 'A-TEST', 'Asset di prova', 'HW', 1, 1, 1, 'DISMESSO')
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V14 codice asset duplicato nella stessa organizzazione', $q$
    INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, tipo_asset_codice, riservatezza, integrita, disponibilita)
    VALUES (nis2_test.org('acquedotto'), 'A-WEB', 'Duplicato', 'SW', 1, 1, 1)
$q$, '23505');

SELECT nis2_test.errore_atteso('vincoli', 'V15 stesso codice asset in un''altra organizzazione (ammesso)', $q$
    INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, tipo_asset_codice, riservatezza, integrita, disponibilita)
    VALUES (nis2_test.org('cloudnova'), 'A-WEB', 'Codice uguale, organizzazione diversa', 'SW', 1, 1, 1)
$q$, '00000');

SELECT nis2_test.errore_atteso('vincoli', 'V16 tipo di asset inesistente', $q$
    INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, tipo_asset_codice, riservatezza, integrita, disponibilita)
    VALUES (nis2_test.org('acquedotto'), 'A-TEST', 'Asset di prova', 'XYZ', 1, 1, 1)
$q$, '23503');

SELECT nis2_test.errore_atteso('vincoli', 'V17 spostamento di un asset in un''altra organizzazione', $q$
    UPDATE nis2.asset SET organizzazione_id = nis2_test.org('cloudnova') WHERE id = nis2_test.asset('A-WEB')
$q$, 'NS006');

-- Dipendenze -------------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V18 dipendenza che chiude un ciclo (UPS -> SCADA)', $q$
    INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza)
    VALUES (nis2_test.asset('A-UPS01'), nis2_test.asset('A-SCADA'), 'APPLICATIVA')
$q$, 'NS002');

SELECT nis2_test.errore_atteso('vincoli', 'V19 autodipendenza', $q$
    INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza)
    VALUES (nis2_test.asset('A-SCADA'), nis2_test.asset('A-SCADA'), 'APPLICATIVA')
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V20 dipendenza tra asset di organizzazioni diverse', $q$
    INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza)
    VALUES (nis2_test.asset('A-SCADA'), nis2_test.asset('B-NET'), 'RETE')
$q$, 'NS001');

SELECT nis2_test.errore_atteso('vincoli', 'V21 nuova dipendenza aciclica (ammessa)', $q$
    INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza)
    VALUES (nis2_test.asset('A-SIEM'), nis2_test.asset('A-NET01'), 'RETE')
$q$, '00000');

SELECT nis2_test.errore_atteso('vincoli', 'V22 tipo di dipendenza non previsto', $q$
    INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza)
    VALUES (nis2_test.asset('A-WEB'), nis2_test.asset('A-MAIL'), 'AMICIZIA')
$q$, '23514');

-- Servizi ----------------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V23 categoria diversa dalla pre-assegnata senza motivazione', $q$
    INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
                               categoria_codice, ambito, responsabile_id)
    VALUES (nis2_test.org('acquedotto'), 'A-S99', 'Servizio di prova', 'Prova', 'MA05', 'ALTO', 'ESTERNO',
            nis2_test.persona('Conti'))
$q$, 'NS003');

SELECT nis2_test.errore_atteso('vincoli', 'V24 motivazione composta da soli spazi', $q$
    INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
                               categoria_codice, motivazione_scostamento, ambito, responsabile_id)
    VALUES (nis2_test.org('acquedotto'), 'A-S99', 'Servizio di prova', 'Prova', 'MA05', 'ALTO', '   ', 'ESTERNO',
            nis2_test.persona('Conti'))
$q$, 'NS003');

SELECT nis2_test.errore_atteso('vincoli', 'V25 Logistica BASSO: ammessa in ALL1 senza motivazione', $q$
    INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
                               categoria_codice, ambito, responsabile_id)
    VALUES (nis2_test.org('meccanica'), 'C-S99', 'Magazzino materie prime', 'Prova', 'MA07', 'BASSO', 'INTERNO',
            nis2_test.persona('Barbieri'))
$q$, '00000');

SELECT nis2_test.errore_atteso('vincoli', 'V26 Logistica BASSO: in ALL2 richiede motivazione', $q$
    INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
                               categoria_codice, ambito, responsabile_id)
    VALUES (nis2_test.org('cloudnova'), 'B-S99', 'Magazzino ricambi secondario', 'Prova', 'MA07', 'BASSO', 'INTERNO',
            nis2_test.persona('Moretti'))
$q$, 'NS003');

SELECT nis2_test.errore_atteso('vincoli', 'V27 servizio del Perimetro con categoria diversa da ALTO', $q$
    INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
                               categoria_codice, ambito, soggetto_perimetro, responsabile_id)
    VALUES (nis2_test.org('acquedotto'), 'A-S99', 'Servizio di prova', 'Prova', 'MA01', 'MEDIO', 'INTERNO', true,
            nis2_test.persona('Galli'))
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V28 servizio supportato da asset di un''altra organizzazione', $q$
    INSERT INTO nis2.servizio_asset (servizio_id, asset_id)
    VALUES (nis2_test.servizio('A-S01'), nis2_test.asset('B-VIRT'))
$q$, 'NS001');

-- Terze parti ------------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V29 contratto con scadenza precedente alla decorrenza', $q$
    INSERT INTO nis2.contratto_fornitura (organizzazione_id, fornitore_id, codice, oggetto, tipo_fornitura_codice,
                                          criticita, data_inizio, data_fine, referente_fornitore_id)
    VALUES (nis2_test.org('acquedotto'), (SELECT id FROM nis2.fornitore WHERE denominazione = 'TeleRete Italia S.p.A.'),
            'A-C99', 'Prova', 'CONNETTIVITA', 2, '2026-01-01', '2025-01-01', nis2_test.persona('Ferrara'))
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V30 localizzazione dati non in formato ISO 3166-1', $q$
    INSERT INTO nis2.contratto_fornitura (organizzazione_id, fornitore_id, codice, oggetto, tipo_fornitura_codice,
                                          criticita, data_inizio, localizzazione_dati, referente_fornitore_id)
    VALUES (nis2_test.org('acquedotto'), (SELECT id FROM nis2.fornitore WHERE denominazione = 'TeleRete Italia S.p.A.'),
            'A-C99', 'Prova', 'CONNETTIVITA', 2, '2026-01-01', 'it', nis2_test.persona('Ferrara'))
$q$, '23514');

SELECT nis2_test.errore_atteso('vincoli', 'V31 asset collegato al contratto di un''altra organizzazione', $q$
    INSERT INTO nis2.asset_fornitura (asset_id, contratto_id, ruolo_fornitore)
    VALUES (nis2_test.asset('A-SCADA'), nis2_test.contratto('B-C01'), 'EROGAZIONE')
$q$, 'NS001');

SELECT nis2_test.errore_atteso('vincoli', 'V32 cancellazione di una persona referente (RESTRICT)', $q$
    DELETE FROM nis2.persona WHERE id = nis2_test.persona('Ferrara')
$q$, '23503');

-- Storico e profili ------------------------------------------------------------------
SELECT nis2_test.errore_atteso('vincoli', 'V33 modifica di una riga dello storico', $q$
    UPDATE nis2.storico_modifiche SET utente = 'manomissione' WHERE id = (SELECT min(id) FROM nis2.storico_modifiche)
$q$, 'NS005');

SELECT nis2_test.errore_atteso('vincoli', 'V34 cancellazione dallo storico', $q$
    DELETE FROM nis2.storico_modifiche WHERE id = (SELECT min(id) FROM nis2.storico_modifiche)
$q$, 'NS005');

SELECT nis2_test.errore_atteso('vincoli', 'V35 svuotamento dello storico (TRUNCATE)', $q$
    TRUNCATE nis2.storico_modifiche
$q$, 'NS005');

SELECT nis2_test.errore_atteso('vincoli', 'V36 modifica di un profilo già inviato', $q$
    UPDATE nis2.profilo_acn SET note = 'modifica' WHERE stato = 'INVIATO'
$q$, 'NS004');

SELECT nis2_test.errore_atteso('vincoli', 'V37 cancellazione di un profilo già inviato', $q$
    DELETE FROM nis2.profilo_acn WHERE stato = 'INVIATO'
$q$, 'NS004');
