-- =============================================================================
-- Registro NIS2 / ACN - 05_seed_domini.sql
-- Valori di riferimento normativi e tabelle di dominio.
--
-- Fonti: D.Lgs. 138/2024 (allegati I-IV); Determinazione ACN 155238/2026 e relativi
-- Allegati 1 e 2 (macro-aree e categorie pre-assegnate). Le descrizioni delle
-- macro-aree sono sintesi redatte per il progetto: per il testo ufficiale fare
-- riferimento al modello di categorizzazione pubblicato da ACN.
-- I codici qui definiti sono referenziati da CHECK, trigger e viste: non modificarli
-- senza aggiornare gli script 03 e 04.
-- =============================================================================

-- Modelli di categorizzazione -------------------------------------------------------
INSERT INTO nis2.modello_categorizzazione (codice, denominazione, riferimento) VALUES
('ALL1', 'Modello di categorizzazione - Allegato 1',
 'Det. ACN 155238/2026: soggetti di cui all''All. I nn. 1, 2, 5, 6, 7, 10; All. II nn. 1-5; All. IV n. 1 D.Lgs. 138/2024'),
('ALL2', 'Modello di categorizzazione - Allegato 2',
 'Det. ACN 155238/2026: tutti gli altri soggetti NIS');

-- Categorie di rilevanza -----------------------------------------------------------
INSERT INTO nis2.categoria_rilevanza (codice, denominazione, livello, descrizione) VALUES
('MINIMO', 'Impatto minimo', 1, 'Compromissione con impatto minimo sulla capacità di svolgere le attività e i servizi NIS'),
('BASSO',  'Impatto basso',  2, 'Compromissione con impatto basso sulla capacità di svolgere le attività e i servizi NIS'),
('MEDIO',  'Impatto medio',  3, 'Compromissione con impatto medio sulla capacità di svolgere le attività e i servizi NIS'),
('ALTO',   'Impatto alto',   4, 'Compromissione con impatto alto; categoria attribuita d''ufficio ai servizi del Perimetro');

-- Macro-aree del modello di categorizzazione ------------------------------------------
INSERT INTO nis2.macro_area (codice, denominazione, descrizione, ordine) VALUES
('MA01', 'Monitoraggio e controllo',          'Supervisione e controllo di processi, impianti e sistemi (es. telecontrollo, SCADA, sorveglianza, SOC)', 1),
('MA02', 'Produzione di beni e servizi',      'Attività caratteristiche con cui il soggetto produce beni o eroga i propri servizi', 2),
('MA03', 'Ricerca, sviluppo e progettazione', 'Ricerca, sviluppo di prodotti e servizi, progettazione tecnica', 3),
('MA04', 'Gestione finanziaria',              'Tesoreria, pagamenti, contabilità e controllo di gestione', 4),
('MA05', 'Gestione dei clienti',              'Relazione con clienti e utenti: contratti, assistenza, fatturazione, canali digitali', 5),
('MA06', 'Gestione delle risorse umane',      'Selezione, amministrazione del personale, paghe, formazione', 6),
('MA07', 'Logistica',                         'Approvvigionamento, magazzino, trasporti e spedizioni', 7),
('MA08', 'Comunicazione e marketing',         'Comunicazione istituzionale, marketing, relazioni esterne', 8),
('MA09', 'Gestione amministrativa',           'Affari generali, gestione immobili e contratti, adempimenti fiscali e autorizzativi', 9),
('MA10', 'Altri servizi e attività',          'Attività e servizi non riconducibili alle altre macro-aree', 10);

-- Categorie pre-assegnate (Allegato 1 e Allegato 2) --------------------------------------
-- Unica differenza tra i due modelli: Logistica (BASSO nell'Allegato 1, MINIMO nell'Allegato 2)
INSERT INTO nis2.categoria_predefinita (macro_area_codice, modello_codice, categoria_codice) VALUES
('MA01', 'ALL1', 'ALTO'),   ('MA01', 'ALL2', 'ALTO'),
('MA02', 'ALL1', 'MEDIO'),  ('MA02', 'ALL2', 'MEDIO'),
('MA03', 'ALL1', 'MEDIO'),  ('MA03', 'ALL2', 'MEDIO'),
('MA04', 'ALL1', 'BASSO'),  ('MA04', 'ALL2', 'BASSO'),
('MA05', 'ALL1', 'BASSO'),  ('MA05', 'ALL2', 'BASSO'),
('MA06', 'ALL1', 'BASSO'),  ('MA06', 'ALL2', 'BASSO'),
('MA07', 'ALL1', 'BASSO'),  ('MA07', 'ALL2', 'MINIMO'),
('MA08', 'ALL1', 'MINIMO'), ('MA08', 'ALL2', 'MINIMO'),
('MA09', 'ALL1', 'MINIMO'), ('MA09', 'ALL2', 'MINIMO'),
('MA10', 'ALL1', 'MINIMO'), ('MA10', 'ALL2', 'MINIMO');

-- Settori degli allegati del D.Lgs. 138/2024 --------------------------------------------
-- (verificare le denominazioni sulla versione vigente del decreto)
INSERT INTO nis2.settore (codice, denominazione, allegato, numero, modello_codice) VALUES
-- Allegato I - settori altamente critici
('ENERGIA',   'Energia',                                            'I',   1,  'ALL1'),
('TRASPORTI', 'Trasporti',                                          'I',   2,  'ALL1'),
('BANCARIO',  'Settore bancario',                                   'I',   3,  'ALL2'),
('MERC_FIN',  'Infrastrutture dei mercati finanziari',              'I',   4,  'ALL2'),
('SANITA',    'Settore sanitario',                                  'I',   5,  'ALL1'),
('ACQUA_POT', 'Acqua potabile',                                     'I',   6,  'ALL1'),
('ACQUE_REF', 'Acque reflue',                                       'I',   7,  'ALL1'),
('INFR_DIG',  'Infrastrutture digitali',                            'I',   8,  'ALL2'),
('SERV_TIC',  'Gestione dei servizi TIC (business-to-business)',    'I',   9,  'ALL2'),
('SPAZIO',    'Spazio',                                             'I',   10, 'ALL1'),
-- Allegato II - altri settori critici
('POSTALI',   'Servizi postali e di corriere',                      'II',  1,  'ALL1'),
('RIFIUTI',   'Gestione dei rifiuti',                               'II',  2,  'ALL1'),
('CHIMICA',   'Fabbricazione, produzione e distribuzione di sostanze chimiche', 'II', 3, 'ALL1'),
('ALIMENTI',  'Produzione, trasformazione e distribuzione di alimenti', 'II', 4, 'ALL1'),
('FABBRIC',   'Fabbricazione',                                      'II',  5,  'ALL1'),
('SERV_DIG',  'Fornitori di servizi digitali',                      'II',  6,  'ALL2'),
('RICERCA',   'Ricerca',                                            'II',  7,  'ALL2'),
-- Allegato III - pubbliche amministrazioni
('PA_CENTR',  'Amministrazioni centrali',                           'III', 1,  'ALL2'),
('PA_REG',    'Amministrazioni regionali',                          'III', 2,  'ALL2'),
('PA_LOC',    'Amministrazioni locali',                             'III', 3,  'ALL2'),
('PA_ALTRI',  'Altri soggetti pubblici',                            'III', 4,  'ALL2'),
-- Allegato IV - ulteriori tipologie di soggetti
('TPL',       'Servizi di trasporto pubblico locale',               'IV',  1,  'ALL1'),
('ISTRUZ',    'Istituti di istruzione che svolgono attività di ricerca', 'IV', 2, 'ALL2'),
('CULTURA',   'Soggetti che svolgono attività di interesse culturale', 'IV', 3, 'ALL2'),
('INHOUSE',   'Società in house, partecipate e a controllo pubblico', 'IV', 4, 'ALL2');

-- Sottosettori (principali) -----------------------------------------------------------
INSERT INTO nis2.sottosettore (codice, settore_codice, denominazione) VALUES
('EN_ELETT',   'ENERGIA',   'Energia elettrica'),
('EN_TELER',   'ENERGIA',   'Teleriscaldamento e teleraffrescamento'),
('EN_PETR',    'ENERGIA',   'Petrolio'),
('EN_GAS',     'ENERGIA',   'Gas'),
('EN_IDROG',   'ENERGIA',   'Idrogeno'),
('TR_AEREO',   'TRASPORTI', 'Trasporto aereo'),
('TR_FERR',    'TRASPORTI', 'Trasporto ferroviario'),
('TR_ACQUA',   'TRASPORTI', 'Trasporto per vie d''acqua'),
('TR_STRADA',  'TRASPORTI', 'Trasporto su strada'),
('FB_DISPMED', 'FABBRIC',   'Fabbricazione di dispositivi medici e dispositivi medico-diagnostici in vitro'),
('FB_ELETTR',  'FABBRIC',   'Fabbricazione di computer e prodotti di elettronica e ottica'),
('FB_APPEL',   'FABBRIC',   'Fabbricazione di apparecchiature elettriche'),
('FB_MACCH',   'FABBRIC',   'Fabbricazione di macchinari e apparecchiature n.c.a.'),
('FB_AUTOV',   'FABBRIC',   'Fabbricazione di autoveicoli, rimorchi e semirimorchi'),
('FB_ALTRI',   'FABBRIC',   'Fabbricazione di altri mezzi di trasporto');

-- Ruoli organizzativi ---------------------------------------------------------------
-- I codici RAPPR_LEGALE, PDC e SPDC sono usati dal vincolo ex_incarico_ruolo_unico.
-- Il flag "obbligatorio" alimenta il controllo QC01 ed è configurabile.
INSERT INTO nis2.ruolo (codice, denominazione, descrizione, riferimento_normativo, obbligatorio, ordine) VALUES
('RAPPR_LEGALE', 'Rappresentante legale',
 'Rappresentante legale del soggetto o suo delegato', 'D.Lgs. 138/2024, art. 7', true, 1),
('PDC',          'Punto di contatto',
 'Interlocutore di ACN per gli adempimenti NIS; cura le comunicazioni sulla piattaforma', 'D.Lgs. 138/2024, art. 7', true, 2),
('SPDC',         'Sostituto del punto di contatto',
 'Sostituisce il punto di contatto in caso di assenza o impedimento', 'D.Lgs. 138/2024, art. 7', false, 3),
('REF_CSIRT',    'Referente CSIRT',
 'Referente per le interlocuzioni con il CSIRT Italia e la notifica degli incidenti', 'Determinazioni ACN sulla piattaforma NIS', true, 4),
('SREF_CSIRT',   'Sostituto del referente CSIRT',
 'Sostituisce il referente CSIRT', 'Determinazioni ACN sulla piattaforma NIS', false, 5),
('ORG_AMM',      'Componente degli organi di amministrazione e direttivi',
 'Approva le misure di gestione del rischio e ne sovrintende l''attuazione', 'D.Lgs. 138/2024, art. 23', false, 6),
('RESP_SIC',     'Responsabile della sicurezza informatica',
 'Responsabile (CISO) dell''attuazione delle misure di sicurezza', 'Misure di base ACN, GV.RR', false, 7),
('DPO',          'Responsabile della protezione dei dati',
 'Data Protection Officer', 'Reg. (UE) 2016/679, art. 37', false, 8);

-- Livelli di criticità ---------------------------------------------------------------
INSERT INTO nis2.livello_criticita (livello, codice, denominazione, descrizione) VALUES
(1, 'BASSA',   'Bassa',   'Compromissione con effetti trascurabili o facilmente recuperabili'),
(2, 'MEDIA',   'Media',   'Compromissione con effetti limitati su singoli processi'),
(3, 'ALTA',    'Alta',    'Compromissione con effetti rilevanti su servizi NIS o dati di terzi'),
(4, 'CRITICA', 'Critica', 'Compromissione che interrompe servizi essenziali o incide sulla sicurezza fisica');

-- Tipologie di asset (sottocategorie ID.AM del Framework nazionale) ---------------------
INSERT INTO nis2.tipo_asset (codice, denominazione, descrizione, riferimento_fncs) VALUES
('HW',           'Dispositivo hardware',            'Server, postazioni, apparati di rete e di sicurezza',          'ID.AM-01'),
('OT',           'Sistema di controllo industriale','PLC, RTU, SCADA, HMI e altri sistemi OT',                       'ID.AM-01'),
('SW',           'Software e applicazione',         'Applicazioni, piattaforme, sistemi operativi e servizi interni','ID.AM-02'),
('RETE',         'Rete e flusso di comunicazione',  'Reti, collegamenti, flussi di dati autorizzati',               'ID.AM-03'),
('SERV_CLOUD',   'Servizio di terza parte',         'Servizi cloud e servizi erogati da fornitori',                 'ID.AM-04'),
('DATI',         'Dati e basi di dati',             'Basi di dati, archivi, dataset e relativi metadati',           'ID.AM-07'),
('INFRA_FISICA', 'Infrastruttura fisica',           'Data center, locali tecnici, alimentazione e condizionamento', NULL),
('IP_PUBBLICO',  'Spazio di indirizzamento IP pubblico', 'Blocchi di indirizzi IP pubblici in notazione CIDR',     'Art. 7 D.Lgs. 138/2024'),
('DOMINIO',      'Nome di dominio',                 'Nomi di dominio in uso o nella disponibilità del soggetto',    'Art. 7 D.Lgs. 138/2024');

-- Tipologie di fornitura (GV.SC-04) ---------------------------------------------------
INSERT INTO nis2.tipo_fornitura (codice, denominazione, descrizione) VALUES
('CLOUD_IAAS',   'Cloud IaaS/PaaS',                     'Infrastruttura o piattaforma in cloud'),
('CLOUD_SAAS',   'Software as a Service',               'Applicazioni erogate in modalità SaaS'),
('HOSTING',      'Hosting e housing',                   'Ospitalità di apparati o sistemi presso data center di terzi'),
('CONNETTIVITA', 'Connettività e telecomunicazioni',    'Collegamenti dati, reti private, accesso a Internet'),
('MSSP',         'Servizi gestiti di sicurezza',        'SOC, monitoraggio, risposta agli incidenti'),
('SVILUPPO_SW',  'Sviluppo e manutenzione software',    'Sviluppo, manutenzione correttiva ed evolutiva'),
('LICENZA_SW',   'Licenze software',                    'Licenze d''uso e relativo supporto'),
('MANUT_HW',     'Manutenzione hardware e impianti',    'Manutenzione di apparati, impianti OT e infrastruttura fisica'),
('CONSULENZA',   'Consulenza e servizi professionali',  'Servizi professionali e consulenziali');
