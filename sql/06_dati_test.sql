-- =============================================================================
-- Registro NIS2 / ACN - 06_dati_test.sql
-- Dataset SIMULATO generato da tools/genera_dati_test.py: NON modificare a mano.
-- Tre organizzazioni fittizie:
--   09900110018  Acquedotto Sabino Servizi Idrici S.p.A.  (acqua potabile, modello ALL1, essenziale)
--   09900220023  CloudNova Data Center S.p.A.             (infrastrutture digitali, ALL2, essenziale)
--   09900330038  Meccanica Tirrena S.r.l.                 (fabbricazione, ALL1, importante)
-- Identificativi con carattere di controllo volutamente errato, domini .example (RFC 2606),
-- indirizzi IP dei blocchi di documentazione (RFC 5737).
-- =============================================================================

BEGIN;
SELECT set_config('nis2.utente', 'caricamento_dati_test', true);

-- Funzioni di appoggio temporanee (solo per questa sessione): risolvono le chiavi
-- naturali negli identificativi surrogati, rendendo lo script leggibile e indipendente
-- dai valori generati dalle colonne IDENTITY.
CREATE FUNCTION pg_temp.org(p_cf text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT id FROM nis2.organizzazione WHERE codice_fiscale = p_cf $$;
CREATE FUNCTION pg_temp.persona(p_email text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT id FROM nis2.persona WHERE lower(email) = lower(p_email) $$;
CREATE FUNCTION pg_temp.asset(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT a.id FROM nis2.asset a JOIN nis2.organizzazione o ON o.id = a.organizzazione_id
   WHERE o.codice_fiscale = p_cf AND a.codice = p_codice $$;
CREATE FUNCTION pg_temp.servizio(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT s.id FROM nis2.servizio s JOIN nis2.organizzazione o ON o.id = s.organizzazione_id
   WHERE o.codice_fiscale = p_cf AND s.codice = p_codice $$;
CREATE FUNCTION pg_temp.contratto(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT c.id FROM nis2.contratto_fornitura c JOIN nis2.organizzazione o ON o.id = c.organizzazione_id
   WHERE o.codice_fiscale = p_cf AND c.codice = p_codice $$;
CREATE FUNCTION pg_temp.fornitore(p_paese text, p_idf text) RETURNS bigint LANGUAGE sql STABLE AS
$$ SELECT id FROM nis2.fornitore WHERE paese = p_paese AND identificativo_fiscale = p_idf $$;

-- Organizzazioni -----------------------------------------------------------------
INSERT INTO nis2.organizzazione (codice_fiscale, partita_iva, denominazione, tipo_soggetto, dimensione,
    indirizzo_sede_legale, cap, comune, provincia, domicilio_digitale, email, telefono, data_inclusione_elenco) VALUES
('09900110018', '09900110018', 'Acquedotto Sabino Servizi Idrici S.p.A.', 'ESSENZIALE', 'GRANDE',
    'Via delle Sorgenti 12', '02100', 'Rieti', 'RI', 'protocollo@pec.acquedotto-sabino.example', 'nis@acquedotto-sabino.example', '+39 0746 000100', '2025-04-15'),
('09900220023', '09900220023', 'CloudNova Data Center S.p.A.', 'ESSENZIALE', 'MEDIA',
    'Viale dell''Innovazione 40', '20126', 'Milano', 'MI', 'cloudnova@pec.cloudnova.example', 'compliance@cloudnova.example', '+39 02 0000200', '2025-04-15'),
('09900330038', '09900330038', 'Meccanica Tirrena S.r.l.', 'IMPORTANTE', 'MEDIA',
    'Via del Porto 8', '04100', 'Latina', 'LT', 'meccanicatirrena@pec.meccanica-tirrena.example', 'info@meccanica-tirrena.example', '+39 0773 000300', '2025-04-15');

INSERT INTO nis2.organizzazione_settore (organizzazione_id, settore_codice, sottosettore_codice, principale) VALUES
(pg_temp.org('09900110018'), 'ACQUA_POT', NULL, true),
(pg_temp.org('09900110018'), 'ACQUE_REF', NULL, false),
(pg_temp.org('09900220023'), 'INFR_DIG', NULL, true),
(pg_temp.org('09900220023'), 'SERV_TIC', NULL, false),
(pg_temp.org('09900330038'), 'FABBRIC', 'FB_MACCH', true);

-- Persone (interni e referenti dei fornitori) ----------------------------------------
INSERT INTO nis2.persona (nome, cognome, codice_fiscale, email, telefono, qualifica) VALUES
('Maria', 'Rossi', 'RSSMRA68C54Z999V', 'maria.rossi@acquedotto-sabino.example', '+39 0746 000101', 'Amministratrice delegata'),
('Luca', 'Bianchi', 'BNCLCU79L02Z999K', 'luca.bianchi@acquedotto-sabino.example', '+39 0746 000102', 'Responsabile sistemi informativi'),
('Giulia', 'Verdi', 'VRDGLI88S63Z999Z', 'giulia.verdi@acquedotto-sabino.example', '+39 0746 000103', 'Specialista sicurezza ICT'),
('Marco', 'Neri', NULL, 'marco.neri@acquedotto-sabino.example', '+39 0746 000104', 'Chief Information Security Officer'),
('Anna', 'Galli', NULL, 'anna.galli@acquedotto-sabino.example', '+39 0746 000105', 'Responsabile telecontrollo e automazione'),
('Paolo', 'Conti', NULL, 'paolo.conti@acquedotto-sabino.example', NULL, 'Responsabile area clienti'),
('Laura', 'Ricci', NULL, 'laura.ricci@acquedotto-sabino.example', NULL, 'Responsabile risorse umane'),
('Sara', 'Marino', NULL, 'sara.marino@acquedotto-sabino.example', NULL, 'Responsabile della protezione dei dati'),
('Roberto', 'Ferri', 'FRRRBR61A30Z999O', 'roberto.ferri@acquedotto-sabino.example', '+39 0746 000109', 'Responsabile ICT (fino a giugno 2025)'),
('Stefano', 'Greco', 'GRCSTF72E09Z999S', 'stefano.greco@cloudnova.example', '+39 02 0000201', 'Amministratore delegato'),
('Elena', 'Costa', 'CSTLNE83P57Z999O', 'elena.costa@cloudnova.example', '+39 02 0000202', 'Head of Compliance'),
('Davide', 'Rizzo', NULL, 'davide.rizzo@cloudnova.example', '+39 02 0000203', 'Security engineer'),
('Chiara', 'Fontana', NULL, 'chiara.fontana@cloudnova.example', '+39 02 0000204', 'Chief Information Security Officer'),
('Alessandro', 'Moretti', NULL, 'alessandro.moretti@cloudnova.example', NULL, 'Responsabile operations data center'),
('Federica', 'Leone', NULL, 'federica.leone@cloudnova.example', '+39 02 0000206', 'Customer success manager'),
('Francesco', 'Serra', 'SRRFRN65D04Z999U', 'francesco.serra@meccanica-tirrena.example', '+39 0773 000301', 'Amministratore unico'),
('Valentina', 'Lombardi', 'LMBVLN85B51Z999E', 'valentina.lombardi@meccanica-tirrena.example', '+39 0773 000302', 'Responsabile qualità e IT'),
('Giorgio', 'Barbieri', NULL, 'giorgio.barbieri@meccanica-tirrena.example', NULL, 'Responsabile di produzione'),
('Martina', 'Pellegrini', NULL, 'martina.pellegrini@meccanica-tirrena.example', NULL, 'Responsabile commerciale'),
('Jean', 'Muller', NULL, 'jean.muller@nimbus-cloud.example', '+352 000 0001', 'Account manager'),
('Carlo', 'Ferrara', NULL, 'carlo.ferrara@telerete.example', '+39 06 0000401', 'Key account manager'),
('Irene', 'Gatti', NULL, 'irene.gatti@securops.example', '+39 06 0000402', 'Service delivery manager'),
('Nicola', 'Esposito', NULL, 'nicola.esposito@aquasoft.example', '+39 06 0000403', 'Project manager'),
('John', 'Carter', NULL, 'john.carter@atlantic-saas.example', '+1 555 0000404', 'Customer success manager'),
('Simone', 'Ruggiero', NULL, 'simone.ruggiero@elettroimpianti-laziali.example', '+39 0746 000405', 'Responsabile assistenza'),
('Klaus', 'Weber', NULL, 'klaus.weber@industrial-automation.example', '+49 89 0000406', 'Service engineer');

-- Incarichi ------------------------------------------------------------------------
INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio, data_fine, atto_nomina) VALUES
(pg_temp.org('09900110018'), pg_temp.persona('maria.rossi@acquedotto-sabino.example'), 'RAPPR_LEGALE', '2023-01-01', NULL, 'Delibera CdA del 12/12/2022'),
(pg_temp.org('09900110018'), pg_temp.persona('maria.rossi@acquedotto-sabino.example'), 'ORG_AMM', '2023-01-01', NULL, 'Delibera CdA del 12/12/2022'),
(pg_temp.org('09900110018'), pg_temp.persona('giulia.verdi@acquedotto-sabino.example'), 'SPDC', '2024-12-01', NULL, 'Designazione del 25/11/2024'),
(pg_temp.org('09900110018'), pg_temp.persona('marco.neri@acquedotto-sabino.example'), 'RESP_SIC', '2024-01-01', NULL, 'Ordine di servizio 3/2024'),
(pg_temp.org('09900110018'), pg_temp.persona('marco.neri@acquedotto-sabino.example'), 'REF_CSIRT', '2025-05-01', NULL, 'Designazione del 28/04/2025'),
(pg_temp.org('09900110018'), pg_temp.persona('giulia.verdi@acquedotto-sabino.example'), 'SREF_CSIRT', '2025-05-01', NULL, 'Designazione del 28/04/2025'),
(pg_temp.org('09900110018'), pg_temp.persona('sara.marino@acquedotto-sabino.example'), 'DPO', '2018-05-25', NULL, 'Atto di nomina del 20/05/2018'),
(pg_temp.org('09900110018'), pg_temp.persona('roberto.ferri@acquedotto-sabino.example'), 'PDC', '2024-12-01', NULL, 'Designazione del 25/11/2024'),
(pg_temp.org('09900220023'), pg_temp.persona('stefano.greco@cloudnova.example'), 'RAPPR_LEGALE', '2022-06-01', NULL, 'Statuto e verbale CdA del 30/05/2022'),
(pg_temp.org('09900220023'), pg_temp.persona('elena.costa@cloudnova.example'), 'PDC', '2024-12-15', NULL, 'Designazione del 10/12/2024'),
(pg_temp.org('09900220023'), pg_temp.persona('davide.rizzo@cloudnova.example'), 'SPDC', '2024-12-15', NULL, 'Designazione del 10/12/2024'),
(pg_temp.org('09900220023'), pg_temp.persona('chiara.fontana@cloudnova.example'), 'REF_CSIRT', '2025-05-01', NULL, 'Designazione del 29/04/2025'),
(pg_temp.org('09900220023'), pg_temp.persona('chiara.fontana@cloudnova.example'), 'RESP_SIC', '2023-03-01', NULL, 'Ordine di servizio 7/2023'),
(pg_temp.org('09900330038'), pg_temp.persona('francesco.serra@meccanica-tirrena.example'), 'RAPPR_LEGALE', '2019-01-01', NULL, 'Atto costitutivo'),
(pg_temp.org('09900330038'), pg_temp.persona('valentina.lombardi@meccanica-tirrena.example'), 'PDC', '2025-01-10', NULL, 'Designazione del 08/01/2025');

-- Avvicendamento del punto di contatto: chiusura dell'incarico uscente (UPDATE -> nuova
-- versione e riga di storico) e designazione del nuovo punto di contatto.
UPDATE nis2.incarico SET data_fine = '2025-06-30'
 WHERE organizzazione_id = pg_temp.org('09900110018')
   AND persona_id = pg_temp.persona('roberto.ferri@acquedotto-sabino.example') AND ruolo_codice = 'PDC';
INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio, data_fine, atto_nomina) VALUES
(pg_temp.org('09900110018'), pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), 'PDC', '2025-07-01', NULL, 'Designazione del 20/06/2025');

-- Asset ----------------------------------------------------------------------------
INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, descrizione, tipo_asset_codice,
    riservatezza, integrita, disponibilita, responsabile_id, identificativo_tecnico, ubicazione,
    stato, data_attivazione, data_dismissione) VALUES
(pg_temp.org('09900110018'), 'A-DC01', 'Data center primario', 'Locale tecnico principale presso la sede di Rieti', 'INFRA_FISICA',
    2, 3, 4, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), NULL, 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2015-03-01', NULL),
(pg_temp.org('09900110018'), 'A-UPS01', 'Gruppi di continuità e generatore', 'UPS e gruppo elettrogeno a servizio del data center e della rete di telecontrollo', 'INFRA_FISICA',
    1, 2, 4, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), NULL, 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2015-03-01', NULL),
(pg_temp.org('09900110018'), 'A-NET01', 'Rete MPLS di telecontrollo', 'Collegamenti tra centro di controllo, impianti e serbatoi', 'RETE',
    2, 4, 4, pg_temp.persona('anna.galli@acquedotto-sabino.example'), NULL, 'Territorio servito', 'ATTIVO', '2018-09-01', NULL),
(pg_temp.org('09900110018'), 'A-SW01', 'Switch di core della rete di telecontrollo', 'Apparato di commutazione centrale della rete OT', 'HW',
    1, 2, 2, NULL, 'sw-core-01.ot.local', 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2019-05-01', NULL),
(pg_temp.org('09900110018'), 'A-SRV01', 'Cluster di virtualizzazione', 'Cluster di produzione che ospita SCADA, historian e servizi interni', 'HW',
    3, 3, 4, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), 'vcl-prod-01', 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2020-01-15', NULL),
(pg_temp.org('09900110018'), 'A-SCADA', 'Piattaforma SCADA di telecontrollo', 'Supervisione e comando degli impianti di captazione, potabilizzazione e distribuzione', 'OT',
    3, 4, 4, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 'scada.ot.local', 'Rieti, centro di controllo', 'ATTIVO', '2020-06-01', NULL),
(pg_temp.org('09900110018'), 'A-PLC01', 'PLC degli impianti di potabilizzazione', 'Controllori logici degli impianti di trattamento', 'OT',
    2, 4, 4, pg_temp.persona('anna.galli@acquedotto-sabino.example'), NULL, 'Impianti di potabilizzazione', 'ATTIVO', '2017-10-01', NULL),
(pg_temp.org('09900110018'), 'A-HIST', 'Historian dei dati di processo', 'Archivio delle serie storiche di processo', 'DATI',
    2, 3, 3, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 'historian.ot.local', 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2021-02-01', NULL),
(pg_temp.org('09900110018'), 'A-AD', 'Directory e gestione delle identità', 'Servizio di directory e autenticazione centralizzata', 'SW',
    3, 3, 3, pg_temp.persona('marco.neri@acquedotto-sabino.example'), 'ad.acquedotto-sabino.example', 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2016-01-01', NULL),
(pg_temp.org('09900110018'), 'A-BKP', 'Piattaforma di backup e replica', 'Backup dei sistemi e replica verso il sito di disaster recovery', 'SW',
    3, 3, 2, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), NULL, 'Rieti e cloud (DR)', 'ATTIVO', '2021-09-01', NULL),
(pg_temp.org('09900110018'), 'A-SIEM', 'SIEM e raccolta log', 'Raccolta e correlazione degli eventi di sicurezza per il SOC gestito', 'SERV_CLOUD',
    3, 3, 2, pg_temp.persona('marco.neri@acquedotto-sabino.example'), NULL, 'Fornitore MSSP', 'ATTIVO', '2024-03-01', NULL),
(pg_temp.org('09900110018'), 'A-CRM', 'CRM e fatturazione utenze', 'Piattaforma SaaS di gestione clienti e fatturazione', 'SERV_CLOUD',
    4, 3, 3, pg_temp.persona('paolo.conti@acquedotto-sabino.example'), NULL, 'Cloud del fornitore', 'ATTIVO', '2022-01-10', NULL),
(pg_temp.org('09900110018'), 'A-DBUT', 'Anagrafica utenze e letture', 'Base dati delle utenze e delle letture dei contatori', 'DATI',
    4, 3, 2, pg_temp.persona('paolo.conti@acquedotto-sabino.example'), NULL, 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2022-01-10', NULL),
(pg_temp.org('09900110018'), 'A-WEB', 'Portale web clienti', 'Sportello online per pratiche e pagamenti', 'SW',
    2, 2, 2, NULL, 'www.acquedotto-sabino.example', 'Rieti, Via delle Sorgenti 12', 'ATTIVO', '2022-05-01', NULL),
(pg_temp.org('09900110018'), 'A-MAIL', 'Posta elettronica', 'Servizio di posta elettronica in SaaS', 'SERV_CLOUD',
    2, 2, 2, NULL, NULL, 'Cloud del fornitore', 'ATTIVO', '2019-01-01', NULL),
(pg_temp.org('09900110018'), 'A-IP01', 'Blocco IP pubblico della sede', 'Indirizzi pubblici per servizi esposti', 'IP_PUBBLICO',
    1, 2, 2, NULL, '203.0.113.0/28', NULL, 'ATTIVO', '2018-01-01', NULL),
(pg_temp.org('09900110018'), 'A-DOM01', 'Dominio istituzionale', 'Dominio per sito, posta e servizi online', 'DOMINIO',
    1, 3, 3, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), 'acquedotto-sabino.example', NULL, 'ATTIVO', '2010-01-01', NULL),
(pg_temp.org('09900110018'), 'A-OLD', 'Server di telecontrollo legacy', 'Vecchio server SCADA sostituito dalla nuova piattaforma', 'HW',
    3, 3, 3, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 'scada-old.ot.local', 'Rieti, Via delle Sorgenti 12', 'DISMESSO', '2012-01-01', '2025-12-31'),
(pg_temp.org('09900220023'), 'B-DCMI', 'Data center di Milano', 'Sito primario tier III', 'INFRA_FISICA',
    2, 3, 4, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, 'Milano', 'ATTIVO', '2016-09-01', NULL),
(pg_temp.org('09900220023'), 'B-DCRM', 'Data center di Roma', 'Sito di disaster recovery', 'INFRA_FISICA',
    2, 3, 3, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, 'Roma', 'ATTIVO', '2019-03-01', NULL),
(pg_temp.org('09900220023'), 'B-NET', 'Backbone di rete e peering', 'Rete di trasporto, peering e accesso Internet', 'RETE',
    2, 4, 4, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, 'Milano e Roma', 'ATTIVO', '2016-09-01', NULL),
(pg_temp.org('09900220023'), 'B-VIRT', 'Piattaforma di virtualizzazione multi-tenant', 'Infrastruttura IaaS erogata ai clienti', 'SW',
    4, 4, 4, pg_temp.persona('alessandro.moretti@cloudnova.example'), 'iaas.cloudnova.example', 'Milano', 'ATTIVO', '2018-01-15', NULL),
(pg_temp.org('09900220023'), 'B-REPL', 'Replica geografica', 'Replica sincrona e asincrona verso il sito di DR', 'RETE',
    2, 3, 3, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, 'Milano - Roma', 'ATTIVO', '2019-03-01', NULL),
(pg_temp.org('09900220023'), 'B-PORT', 'Portale clienti e provisioning', 'Self-service per ordini, provisioning e ticket', 'SW',
    3, 3, 3, pg_temp.persona('federica.leone@cloudnova.example'), 'portal.cloudnova.example', 'Milano', 'ATTIVO', '2020-02-01', NULL),
(pg_temp.org('09900220023'), 'B-DBCLI', 'Anagrafica e contratti clienti', 'Base dati clienti, contratti e fatturazione', 'DATI',
    4, 3, 2, pg_temp.persona('federica.leone@cloudnova.example'), NULL, 'Milano', 'ATTIVO', '2020-02-01', NULL),
(pg_temp.org('09900220023'), 'B-NOC', 'Sistema di monitoraggio NOC', 'Monitoraggio di impianti, rete e piattaforme', 'SW',
    2, 3, 3, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, 'Milano', 'ATTIVO', '2017-05-01', NULL),
(pg_temp.org('09900220023'), 'B-IP', 'Blocco IP pubblico clienti', 'Indirizzi assegnati ai servizi dei clienti', 'IP_PUBBLICO',
    1, 3, 4, pg_temp.persona('alessandro.moretti@cloudnova.example'), '198.51.100.0/24', NULL, 'ATTIVO', '2016-09-01', NULL),
(pg_temp.org('09900220023'), 'B-DOM', 'Dominio aziendale', 'Dominio per portale e posta', 'DOMINIO',
    1, 3, 3, pg_temp.persona('elena.costa@cloudnova.example'), 'cloudnova.example', NULL, 'ATTIVO', '2015-01-01', NULL),
(pg_temp.org('09900220023'), 'B-HR', 'Gestionale paghe', 'Applicazione SaaS per paghe e presenze', 'SERV_CLOUD',
    3, 2, 2, pg_temp.persona('stefano.greco@cloudnova.example'), NULL, 'Cloud del fornitore', 'ATTIVO', '2021-01-01', NULL),
(pg_temp.org('09900330038'), 'C-ERP', 'ERP gestionale', 'ERP ospitato presso il data center del fornitore', 'SERV_CLOUD',
    3, 3, 3, pg_temp.persona('valentina.lombardi@meccanica-tirrena.example'), NULL, 'Data center del fornitore', 'ATTIVO', '2024-01-01', NULL),
(pg_temp.org('09900330038'), 'C-MES', 'MES di reparto', 'Manufacturing execution system', 'SW',
    2, 3, 3, pg_temp.persona('giorgio.barbieri@meccanica-tirrena.example'), NULL, 'Stabilimento di Latina', 'ATTIVO', '2021-04-01', NULL),
(pg_temp.org('09900330038'), 'C-CNC', 'Centri di lavoro a controllo numerico', 'Macchine utensili CNC e relativi controllori', 'OT',
    1, 3, 4, pg_temp.persona('giorgio.barbieri@meccanica-tirrena.example'), NULL, 'Stabilimento di Latina', 'ATTIVO', '2019-06-01', NULL),
(pg_temp.org('09900330038'), 'C-NAS', 'File server progetti CAD', 'Archivio dei disegni e dei progetti dei clienti', 'DATI',
    4, 3, 2, pg_temp.persona('valentina.lombardi@meccanica-tirrena.example'), NULL, 'Stabilimento di Latina', 'ATTIVO', '2018-02-01', NULL),
(pg_temp.org('09900330038'), 'C-NET', 'Rete di stabilimento', 'Rete di ufficio e di reparto', 'RETE',
    1, 2, 3, pg_temp.persona('valentina.lombardi@meccanica-tirrena.example'), NULL, 'Stabilimento di Latina', 'ATTIVO', '2018-02-01', NULL),
(pg_temp.org('09900330038'), 'C-DOM', 'Dominio aziendale', 'Dominio per sito e posta', 'DOMINIO',
    1, 2, 2, NULL, 'meccanica-tirrena.example', NULL, 'ATTIVO', '2012-01-01', NULL);

-- Dipendenze tra asset (grafo aciclico) ------------------------------------------------
INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza) VALUES
(pg_temp.asset('09900110018', 'A-SCADA'), pg_temp.asset('09900110018', 'A-SRV01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-SCADA'), pg_temp.asset('09900110018', 'A-NET01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-SCADA'), pg_temp.asset('09900110018', 'A-SW01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-SCADA'), pg_temp.asset('09900110018', 'A-AD'), 'AUTENTICAZIONE'),
(pg_temp.asset('09900110018', 'A-PLC01'), pg_temp.asset('09900110018', 'A-NET01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-HIST'), pg_temp.asset('09900110018', 'A-SRV01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-HIST'), pg_temp.asset('09900110018', 'A-SCADA'), 'DATI'),
(pg_temp.asset('09900110018', 'A-SRV01'), pg_temp.asset('09900110018', 'A-DC01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-SRV01'), pg_temp.asset('09900110018', 'A-BKP'), 'BACKUP'),
(pg_temp.asset('09900110018', 'A-BKP'), pg_temp.asset('09900110018', 'A-DC01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-DC01'), pg_temp.asset('09900110018', 'A-UPS01'), 'ALIMENTAZIONE'),
(pg_temp.asset('09900110018', 'A-NET01'), pg_temp.asset('09900110018', 'A-UPS01'), 'ALIMENTAZIONE'),
(pg_temp.asset('09900110018', 'A-AD'), pg_temp.asset('09900110018', 'A-SRV01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-DBUT'), pg_temp.asset('09900110018', 'A-SRV01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-CRM'), pg_temp.asset('09900110018', 'A-DBUT'), 'DATI'),
(pg_temp.asset('09900110018', 'A-WEB'), pg_temp.asset('09900110018', 'A-CRM'), 'APPLICATIVA'),
(pg_temp.asset('09900110018', 'A-WEB'), pg_temp.asset('09900110018', 'A-IP01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-WEB'), pg_temp.asset('09900110018', 'A-DOM01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-MAIL'), pg_temp.asset('09900110018', 'A-DOM01'), 'RETE'),
(pg_temp.asset('09900110018', 'A-OLD'), pg_temp.asset('09900110018', 'A-NET01'), 'RETE'),
(pg_temp.asset('09900220023', 'B-VIRT'), pg_temp.asset('09900220023', 'B-DCMI'), 'HOSTING'),
(pg_temp.asset('09900220023', 'B-VIRT'), pg_temp.asset('09900220023', 'B-NET'), 'RETE'),
(pg_temp.asset('09900220023', 'B-VIRT'), pg_temp.asset('09900220023', 'B-REPL'), 'BACKUP'),
(pg_temp.asset('09900220023', 'B-VIRT'), pg_temp.asset('09900220023', 'B-IP'), 'RETE'),
(pg_temp.asset('09900220023', 'B-REPL'), pg_temp.asset('09900220023', 'B-DCRM'), 'HOSTING'),
(pg_temp.asset('09900220023', 'B-PORT'), pg_temp.asset('09900220023', 'B-VIRT'), 'HOSTING'),
(pg_temp.asset('09900220023', 'B-PORT'), pg_temp.asset('09900220023', 'B-DBCLI'), 'DATI'),
(pg_temp.asset('09900220023', 'B-PORT'), pg_temp.asset('09900220023', 'B-DOM'), 'RETE'),
(pg_temp.asset('09900220023', 'B-DBCLI'), pg_temp.asset('09900220023', 'B-VIRT'), 'HOSTING'),
(pg_temp.asset('09900220023', 'B-NOC'), pg_temp.asset('09900220023', 'B-NET'), 'RETE'),
(pg_temp.asset('09900220023', 'B-NET'), pg_temp.asset('09900220023', 'B-DCMI'), 'HOSTING'),
(pg_temp.asset('09900330038', 'C-MES'), pg_temp.asset('09900330038', 'C-NET'), 'RETE'),
(pg_temp.asset('09900330038', 'C-MES'), pg_temp.asset('09900330038', 'C-ERP'), 'APPLICATIVA'),
(pg_temp.asset('09900330038', 'C-CNC'), pg_temp.asset('09900330038', 'C-MES'), 'APPLICATIVA'),
(pg_temp.asset('09900330038', 'C-NAS'), pg_temp.asset('09900330038', 'C-NET'), 'RETE');

-- Servizi (la categoria diversa dalla pre-assegnata richiede la motivazione) ------------
INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,
    categoria_codice, motivazione_scostamento, ambito, soggetto_perimetro, responsabile_id, rto_ore, rpo_ore) VALUES
(pg_temp.org('09900110018'), 'A-S01', 'Potabilizzazione e distribuzione di acqua potabile',
    'Captazione, trattamento e distribuzione dell''acqua potabile agli utenti del territorio servito',
    'MA02', 'ALTO', 'Servizio NIS primario: un''interruzione incide sulla salute pubblica. Valutazione d''impatto BIA-2026-01 del 15/04/2026', 'ESTERNO', false, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 4, 1),
(pg_temp.org('09900110018'), 'A-S02', 'Telecontrollo della rete idrica',
    'Monitoraggio continuo di pressioni, portate e livelli dei serbatoi',
    'MA01', 'ALTO', NULL, 'INTERNO', false, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 2, 1),
(pg_temp.org('09900110018'), 'A-S03', 'Raccolta e depurazione delle acque reflue',
    'Gestione degli impianti di depurazione e della rete fognaria',
    'MA02', 'MEDIO', NULL, 'ESTERNO', false, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 12, 4),
(pg_temp.org('09900110018'), 'A-S04', 'Gestione utenze, letture e fatturazione',
    'Contratti di fornitura, letture dei contatori, fatturazione e incassi',
    'MA05', 'MEDIO', 'Dati personali di oltre 150.000 utenze e fatturazione regolata: valutazione BIA-2026-02 del 15/04/2026', 'ESTERNO', false, pg_temp.persona('paolo.conti@acquedotto-sabino.example'), 48, 24),
(pg_temp.org('09900110018'), 'A-S05', 'Sportello clienti online',
    'Pratiche, pagamenti e segnalazioni tramite portale web',
    'MA05', 'BASSO', NULL, 'ESTERNO', false, pg_temp.persona('paolo.conti@acquedotto-sabino.example'), 72, 24),
(pg_temp.org('09900110018'), 'A-S06', 'Amministrazione del personale e paghe',
    'Gestione giuridica ed economica del personale',
    'MA06', 'BASSO', NULL, 'INTERNO', false, pg_temp.persona('laura.ricci@acquedotto-sabino.example'), NULL, NULL),
(pg_temp.org('09900110018'), 'A-S07', 'Magazzino ricambi e logistica',
    'Gestione dei ricambi per gli impianti e delle movimentazioni',
    'MA07', 'BASSO', NULL, 'INTERNO', false, pg_temp.persona('luca.bianchi@acquedotto-sabino.example'), NULL, NULL),
(pg_temp.org('09900110018'), 'A-S08', 'Controllo dell''impianto strategico di adduzione',
    'Servizio incluso nel Perimetro di sicurezza nazionale cibernetica',
    'MA01', 'ALTO', NULL, 'INTERNO', true, pg_temp.persona('anna.galli@acquedotto-sabino.example'), 1, 0),
(pg_temp.org('09900110018'), 'A-S09', 'Comunicazione istituzionale e avvisi agli utenti',
    'Sito istituzionale, avvisi di interruzione e comunicazioni',
    'MA08', 'MINIMO', NULL, 'ESTERNO', false, pg_temp.persona('paolo.conti@acquedotto-sabino.example'), NULL, NULL),
(pg_temp.org('09900110018'), 'A-S10', 'Monitoraggio della sicurezza informatica',
    'Rilevazione e gestione degli eventi di sicurezza tramite SOC',
    'MA01', 'ALTO', NULL, 'INTERNO', false, pg_temp.persona('marco.neri@acquedotto-sabino.example'), 4, 1),
(pg_temp.org('09900220023'), 'B-S01', 'Colocation e housing',
    'Ospitalità di apparati dei clienti nei data center',
    'MA02', 'ALTO', 'Servizio erogato a soggetti essenziali; SLA di disponibilità 99,98%: valutazione BIA-2026-05 del 20/04/2026', 'ESTERNO', false, pg_temp.persona('alessandro.moretti@cloudnova.example'), 1, 0),
(pg_temp.org('09900220023'), 'B-S02', 'Cloud IaaS per clienti',
    'Macchine virtuali, storage e reti virtuali in modalità self-service',
    'MA02', 'MEDIO', NULL, 'ESTERNO', false, pg_temp.persona('alessandro.moretti@cloudnova.example'), 8, 1),
(pg_temp.org('09900220023'), 'B-S03', 'NOC e monitoraggio dell''infrastruttura',
    'Presidio H24 di impianti, rete e piattaforme',
    'MA01', 'ALTO', NULL, 'INTERNO', false, pg_temp.persona('alessandro.moretti@cloudnova.example'), 1, 0),
(pg_temp.org('09900220023'), 'B-S04', 'Gestione clienti e provisioning',
    'Contratti, ordini, attivazioni e assistenza ai clienti',
    'MA05', 'BASSO', NULL, 'ESTERNO', false, pg_temp.persona('federica.leone@cloudnova.example'), 24, 4),
(pg_temp.org('09900220023'), 'B-S05', 'Logistica apparati e magazzino',
    'Gestione dei ricambi e delle spedizioni di apparati',
    'MA07', 'BASSO', 'Ricambi critici per rispettare i tempi di ripristino contrattuali: valutazione BIA-2026-06 del 20/04/2026', 'INTERNO', false, pg_temp.persona('alessandro.moretti@cloudnova.example'), NULL, NULL),
(pg_temp.org('09900220023'), 'B-S06', 'Amministrazione del personale',
    'Paghe, presenze e adempimenti del personale',
    'MA06', 'BASSO', NULL, 'INTERNO', false, pg_temp.persona('stefano.greco@cloudnova.example'), NULL, NULL),
(pg_temp.org('09900330038'), 'C-S01', 'Produzione di componenti meccanici',
    'Lavorazioni meccaniche di precisione su commessa',
    'MA02', 'MEDIO', NULL, 'ESTERNO', false, pg_temp.persona('giorgio.barbieri@meccanica-tirrena.example'), 24, 8),
(pg_temp.org('09900330038'), 'C-S02', 'Progettazione CAD/CAM',
    'Progettazione e programmazione delle lavorazioni',
    'MA03', 'MEDIO', NULL, 'INTERNO', false, pg_temp.persona('giorgio.barbieri@meccanica-tirrena.example'), 48, 24),
(pg_temp.org('09900330038'), 'C-S03', 'Gestione ordini e clienti',
    'Offerte, ordini, fatturazione ai clienti',
    'MA05', 'BASSO', NULL, 'ESTERNO', false, pg_temp.persona('martina.pellegrini@meccanica-tirrena.example'), 48, 24),
(pg_temp.org('09900330038'), 'C-S04', 'Spedizioni e logistica',
    'Pianificazione e tracciamento delle spedizioni',
    'MA07', 'BASSO', NULL, 'ESTERNO', false, pg_temp.persona('martina.pellegrini@meccanica-tirrena.example'), NULL, NULL);

INSERT INTO nis2.servizio_asset (servizio_id, asset_id, tipo_supporto) VALUES
(pg_temp.servizio('09900110018', 'A-S01'), pg_temp.asset('09900110018', 'A-SCADA'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S01'), pg_temp.asset('09900110018', 'A-PLC01'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S01'), pg_temp.asset('09900110018', 'A-NET01'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S01'), pg_temp.asset('09900110018', 'A-HIST'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S02'), pg_temp.asset('09900110018', 'A-SCADA'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S02'), pg_temp.asset('09900110018', 'A-NET01'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S02'), pg_temp.asset('09900110018', 'A-HIST'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S03'), pg_temp.asset('09900110018', 'A-NET01'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S03'), pg_temp.asset('09900110018', 'A-SCADA'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S04'), pg_temp.asset('09900110018', 'A-CRM'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S04'), pg_temp.asset('09900110018', 'A-DBUT'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S05'), pg_temp.asset('09900110018', 'A-WEB'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S05'), pg_temp.asset('09900110018', 'A-CRM'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S07'), pg_temp.asset('09900110018', 'A-SRV01'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S08'), pg_temp.asset('09900110018', 'A-SCADA'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S09'), pg_temp.asset('09900110018', 'A-MAIL'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S09'), pg_temp.asset('09900110018', 'A-WEB'), 'SECONDARIO'),
(pg_temp.servizio('09900110018', 'A-S10'), pg_temp.asset('09900110018', 'A-SIEM'), 'PRIMARIO'),
(pg_temp.servizio('09900110018', 'A-S10'), pg_temp.asset('09900110018', 'A-AD'), 'SECONDARIO'),
(pg_temp.servizio('09900220023', 'B-S01'), pg_temp.asset('09900220023', 'B-DCMI'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S01'), pg_temp.asset('09900220023', 'B-NET'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S02'), pg_temp.asset('09900220023', 'B-VIRT'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S02'), pg_temp.asset('09900220023', 'B-NET'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S02'), pg_temp.asset('09900220023', 'B-REPL'), 'SECONDARIO'),
(pg_temp.servizio('09900220023', 'B-S03'), pg_temp.asset('09900220023', 'B-NOC'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S04'), pg_temp.asset('09900220023', 'B-PORT'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S04'), pg_temp.asset('09900220023', 'B-DBCLI'), 'PRIMARIO'),
(pg_temp.servizio('09900220023', 'B-S06'), pg_temp.asset('09900220023', 'B-HR'), 'PRIMARIO'),
(pg_temp.servizio('09900330038', 'C-S01'), pg_temp.asset('09900330038', 'C-CNC'), 'PRIMARIO'),
(pg_temp.servizio('09900330038', 'C-S01'), pg_temp.asset('09900330038', 'C-MES'), 'PRIMARIO'),
(pg_temp.servizio('09900330038', 'C-S02'), pg_temp.asset('09900330038', 'C-NAS'), 'PRIMARIO'),
(pg_temp.servizio('09900330038', 'C-S03'), pg_temp.asset('09900330038', 'C-ERP'), 'PRIMARIO'),
(pg_temp.servizio('09900330038', 'C-S04'), pg_temp.asset('09900330038', 'C-ERP'), 'SECONDARIO');

-- Fornitori e contratti ----------------------------------------------------------------
INSERT INTO nis2.fornitore (denominazione, identificativo_fiscale, paese, sito_web, certificazione_iso27001) VALUES
('Nimbus Cloud Europe S.A.', 'LU99000001', 'LU', 'https://www.nimbus-cloud.example', true),
('TeleRete Italia S.p.A.', '09900440043', 'IT', 'https://www.telerete.example', true),
('SecurOps S.r.l.', '09900550056', 'IT', 'https://www.securops.example', true),
('AquaSoft S.r.l.', '09900660061', 'IT', NULL, false),
('Atlantic SaaS Inc.', 'US-EIN-99-0000001', 'US', 'https://www.atlantic-saas.example', true),
('Elettroimpianti Laziali S.r.l.', '09900770076', 'IT', NULL, false),
('CloudNova Data Center S.p.A.', '09900220023', 'IT', 'https://www.cloudnova.example', true),
('Industrial Automation GmbH', 'DE999000001', 'DE', 'https://www.industrial-automation.example', true);

INSERT INTO nis2.contratto_fornitura (organizzazione_id, fornitore_id, codice, oggetto, tipo_fornitura_codice,
    criticita, data_inizio, data_fine, clausole_sicurezza, localizzazione_dati,
    referente_fornitore_id, referente_interno_id) VALUES
(pg_temp.org('09900110018'), pg_temp.fornitore('LU', 'LU99000001'), 'A-C01', 'Replica di disaster recovery in cloud', 'CLOUD_IAAS',
    3, '2023-01-01', NULL, true, 'LU', pg_temp.persona('jean.muller@nimbus-cloud.example'), pg_temp.persona('luca.bianchi@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('IT', '09900440043'), 'A-C02', 'Rete MPLS di telecontrollo e accesso Internet', 'CONNETTIVITA',
    4, '2021-07-01', '2027-06-30', true, 'IT', pg_temp.persona('carlo.ferrara@telerete.example'), pg_temp.persona('anna.galli@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('IT', '09900550056'), 'A-C03', 'Servizio SOC gestito H24', 'MSSP',
    3, '2024-03-01', NULL, true, 'IT', pg_temp.persona('irene.gatti@securops.example'), pg_temp.persona('marco.neri@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('IT', '09900660061'), 'A-C04', 'Manutenzione correttiva ed evolutiva della piattaforma SCADA', 'SVILUPPO_SW',
    4, '2020-06-01', NULL, false, 'IT', pg_temp.persona('nicola.esposito@aquasoft.example'), pg_temp.persona('anna.galli@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('US', 'US-EIN-99-0000001'), 'A-C05', 'Piattaforma CRM e fatturazione in SaaS', 'CLOUD_SAAS',
    3, '2022-01-10', '2026-12-31', true, 'US', pg_temp.persona('john.carter@atlantic-saas.example'), pg_temp.persona('paolo.conti@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('IT', '09900770076'), 'A-C06', 'Manutenzione UPS e gruppi elettrogeni', 'MANUT_HW',
    3, '2023-04-01', NULL, false, NULL, pg_temp.persona('simone.ruggiero@elettroimpianti-laziali.example'), pg_temp.persona('luca.bianchi@acquedotto-sabino.example')),
(pg_temp.org('09900110018'), pg_temp.fornitore('DE', 'DE999000001'), 'A-C07', 'Assistenza tecnica PLC di potabilizzazione', 'MANUT_HW',
    3, '2021-01-01', '2025-12-31', true, 'DE', pg_temp.persona('klaus.weber@industrial-automation.example'), pg_temp.persona('anna.galli@acquedotto-sabino.example')),
(pg_temp.org('09900220023'), pg_temp.fornitore('IT', '09900440043'), 'B-C01', 'Transito IP e fibre metropolitane', 'CONNETTIVITA',
    4, '2020-01-01', NULL, true, 'IT', pg_temp.persona('carlo.ferrara@telerete.example'), pg_temp.persona('alessandro.moretti@cloudnova.example')),
(pg_temp.org('09900220023'), pg_temp.fornitore('IT', '09900550056'), 'B-C02', 'SOC e gestione degli incidenti', 'MSSP',
    3, '2023-06-01', NULL, true, 'IT', pg_temp.persona('irene.gatti@securops.example'), pg_temp.persona('chiara.fontana@cloudnova.example')),
(pg_temp.org('09900220023'), pg_temp.fornitore('IT', '09900770076'), 'B-C03', 'Manutenzione degli impianti elettrici dei data center', 'MANUT_HW',
    3, '2022-01-01', NULL, true, NULL, pg_temp.persona('simone.ruggiero@elettroimpianti-laziali.example'), pg_temp.persona('alessandro.moretti@cloudnova.example')),
(pg_temp.org('09900220023'), pg_temp.fornitore('LU', 'LU99000001'), 'B-C04', 'Gestionale paghe in SaaS', 'CLOUD_SAAS',
    2, '2021-01-01', NULL, true, 'LU', pg_temp.persona('jean.muller@nimbus-cloud.example'), pg_temp.persona('stefano.greco@cloudnova.example')),
(pg_temp.org('09900330038'), pg_temp.fornitore('IT', '09900220023'), 'C-C01', 'Hosting dell''ERP gestionale', 'HOSTING',
    3, '2024-01-01', NULL, true, 'IT', pg_temp.persona('federica.leone@cloudnova.example'), pg_temp.persona('valentina.lombardi@meccanica-tirrena.example')),
(pg_temp.org('09900330038'), pg_temp.fornitore('DE', 'DE999000001'), 'C-C02', 'Assistenza sui centri di lavoro CNC', 'MANUT_HW',
    3, '2023-05-01', NULL, false, 'DE', pg_temp.persona('klaus.weber@industrial-automation.example'), pg_temp.persona('giorgio.barbieri@meccanica-tirrena.example'));

INSERT INTO nis2.asset_fornitura (asset_id, contratto_id, ruolo_fornitore) VALUES
(pg_temp.asset('09900110018', 'A-BKP'), pg_temp.contratto('09900110018', 'A-C01'), 'HOSTING'),
(pg_temp.asset('09900110018', 'A-NET01'), pg_temp.contratto('09900110018', 'A-C02'), 'EROGAZIONE'),
(pg_temp.asset('09900110018', 'A-SIEM'), pg_temp.contratto('09900110018', 'A-C03'), 'GESTIONE'),
(pg_temp.asset('09900110018', 'A-SCADA'), pg_temp.contratto('09900110018', 'A-C04'), 'MANUTENZIONE'),
(pg_temp.asset('09900110018', 'A-HIST'), pg_temp.contratto('09900110018', 'A-C04'), 'SVILUPPO'),
(pg_temp.asset('09900110018', 'A-CRM'), pg_temp.contratto('09900110018', 'A-C05'), 'EROGAZIONE'),
(pg_temp.asset('09900110018', 'A-UPS01'), pg_temp.contratto('09900110018', 'A-C06'), 'MANUTENZIONE'),
(pg_temp.asset('09900110018', 'A-PLC01'), pg_temp.contratto('09900110018', 'A-C07'), 'MANUTENZIONE'),
(pg_temp.asset('09900220023', 'B-NET'), pg_temp.contratto('09900220023', 'B-C01'), 'EROGAZIONE'),
(pg_temp.asset('09900220023', 'B-NOC'), pg_temp.contratto('09900220023', 'B-C02'), 'GESTIONE'),
(pg_temp.asset('09900220023', 'B-DCMI'), pg_temp.contratto('09900220023', 'B-C03'), 'MANUTENZIONE'),
(pg_temp.asset('09900220023', 'B-DCRM'), pg_temp.contratto('09900220023', 'B-C03'), 'MANUTENZIONE'),
(pg_temp.asset('09900220023', 'B-HR'), pg_temp.contratto('09900220023', 'B-C04'), 'EROGAZIONE'),
(pg_temp.asset('09900330038', 'C-ERP'), pg_temp.contratto('09900330038', 'C-C01'), 'HOSTING'),
(pg_temp.asset('09900330038', 'C-CNC'), pg_temp.contratto('09900330038', 'C-C02'), 'MANUTENZIONE');

-- Modifiche successive (versioning e storico) --------------------------------------------
UPDATE nis2.asset SET descrizione = 'Supervisione e comando degli impianti di captazione, potabilizzazione, distribuzione e dei serbatoi' WHERE id = pg_temp.asset('09900110018', 'A-SCADA');
UPDATE nis2.servizio SET rto_ore = 4 WHERE id = pg_temp.servizio('09900220023', 'B-S02');

-- Profilo 2025 dell'Acquedotto: generato alla data del 30/06/2025, validato e registrato
-- come inviato (snapshot immutabile con impronta SHA-256).
SELECT set_config('nis2.data_riferimento', '2025-06-30', true);
DO $$
DECLARE
    v_id bigint;
BEGIN
    v_id := nis2.fn_genera_profilo(pg_temp.org('09900110018'), 'PROFILO_COMPLETO', 2025, 'Profilo trasmesso con l''aggiornamento annuale 2025');
    PERFORM nis2.fn_valida_profilo(v_id);
    PERFORM nis2.fn_registra_invio(v_id, 'ACN-NIS-2025-000417');
END;
$$;
SELECT set_config('nis2.data_riferimento', '', true);

COMMIT;
