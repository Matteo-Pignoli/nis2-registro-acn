-- =============================================================================
-- Registro NIS2 / ACN - 01_schema.sql
-- Schema, domini, tabelle e vincoli di integrità (PK, FK, UNIQUE, CHECK, EXCLUDE)
--
-- Requisiti : PostgreSQL >= 14, estensione btree_gist (contrib)
-- Riferimenti normativi principali:
--   - D.Lgs. 138/2024 (recepimento direttiva NIS2), artt. 7 e 30
--   - Determinazione ACN 164179/2025 (misure di sicurezza di base: ID.AM, GV.SC, GV.RR)
--   - Determinazione ACN 127437/2026 (piattaforma: aggiornamento annuale e continuo)
--   - Determinazione ACN 155238/2026 (elencazione e categorizzazione attività e servizi)
-- =============================================================================

CREATE SCHEMA nis2;
COMMENT ON SCHEMA nis2 IS 'Registro centralizzato di asset, servizi, dipendenze e responsabilità per i profili NIS richiesti da ACN';

-- btree_gist consente vincoli EXCLUDE che combinano uguaglianza (=) e sovrapposizione di intervalli (&&)
CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;

-- -----------------------------------------------------------------------------
-- Funzioni di base (usate nei DEFAULT, quindi create prima delle tabelle)
-- -----------------------------------------------------------------------------

-- Utente applicativo: se l'applicazione imposta SET nis2.utente = '...' viene usato quello,
-- altrimenti l'utente di sessione del DBMS (session_user, non alterato da SECURITY DEFINER).
CREATE OR REPLACE FUNCTION nis2.fn_utente_corrente()
RETURNS text
LANGUAGE sql
STABLE
AS $$
    SELECT coalesce(nullif(current_setting('nis2.utente', true), ''), session_user::text);
$$;

-- Data di riferimento per viste e profili: di default la data odierna, ma impostabile con
-- SET nis2.data_riferimento = 'AAAA-MM-GG' per generare il profilo "alla data" (e per test ripetibili).
CREATE OR REPLACE FUNCTION nis2.fn_data_riferimento()
RETURNS date
LANGUAGE sql
STABLE
AS $$
    SELECT coalesce(nullif(current_setting('nis2.data_riferimento', true), '')::date, current_date);
$$;

-- -----------------------------------------------------------------------------
-- Domini
-- -----------------------------------------------------------------------------
CREATE DOMAIN nis2.dm_email AS varchar(254)
    CONSTRAINT ck_dm_email CHECK (VALUE ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$');
COMMENT ON DOMAIN nis2.dm_email IS 'Indirizzo di posta elettronica (ordinaria o PEC) con controllo sintattico minimo';

-- =============================================================================
-- VERSIONING DEGLI SCRIPT
-- =============================================================================
CREATE TABLE nis2.versione_schema (
    versione        varchar(20)  NOT NULL,
    descrizione     text         NOT NULL,
    script          varchar(100) NOT NULL,
    applicata_il    timestamptz  NOT NULL DEFAULT now(),
    applicata_da    text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_versione_schema PRIMARY KEY (versione)
);
COMMENT ON TABLE nis2.versione_schema IS 'Registro delle versioni dello schema applicate (migrazioni)';
COMMENT ON COLUMN nis2.versione_schema.versione IS 'Numero di versione semantica dello schema (es. 1.0.0)';
COMMENT ON COLUMN nis2.versione_schema.descrizione IS 'Descrizione delle modifiche introdotte';
COMMENT ON COLUMN nis2.versione_schema.script IS 'Script che ha applicato la versione';
COMMENT ON COLUMN nis2.versione_schema.applicata_il IS 'Istante di applicazione';
COMMENT ON COLUMN nis2.versione_schema.applicata_da IS 'Utente che ha applicato la versione';

-- =============================================================================
-- TABELLE DI DOMINIO (valori di riferimento normativi)
-- =============================================================================

CREATE TABLE nis2.modello_categorizzazione (
    codice          varchar(4)   NOT NULL,
    denominazione   varchar(100) NOT NULL,
    riferimento     varchar(200) NOT NULL,
    CONSTRAINT pk_modello_categorizzazione PRIMARY KEY (codice)
);
COMMENT ON TABLE nis2.modello_categorizzazione IS 'Modelli di categorizzazione ACN (Allegato 1 e Allegato 2 della Determinazione 155238/2026)';
COMMENT ON COLUMN nis2.modello_categorizzazione.codice IS 'Codice del modello: ALL1 o ALL2';
COMMENT ON COLUMN nis2.modello_categorizzazione.denominazione IS 'Denominazione del modello';
COMMENT ON COLUMN nis2.modello_categorizzazione.riferimento IS 'Riferimento normativo e ambito di applicazione';

CREATE TABLE nis2.categoria_rilevanza (
    codice          varchar(10)  NOT NULL,
    denominazione   varchar(50)  NOT NULL,
    livello         smallint     NOT NULL,
    descrizione     text,
    CONSTRAINT pk_categoria_rilevanza PRIMARY KEY (codice),
    CONSTRAINT uq_categoria_rilevanza_livello UNIQUE (livello),
    CONSTRAINT ck_categoria_rilevanza_livello CHECK (livello BETWEEN 1 AND 4)
);
COMMENT ON TABLE nis2.categoria_rilevanza IS 'Categorie di rilevanza di attività e servizi (impatto minimo, basso, medio, alto)';
COMMENT ON COLUMN nis2.categoria_rilevanza.codice IS 'Codice della categoria: MINIMO, BASSO, MEDIO, ALTO';
COMMENT ON COLUMN nis2.categoria_rilevanza.denominazione IS 'Denominazione ufficiale (es. Impatto alto)';
COMMENT ON COLUMN nis2.categoria_rilevanza.livello IS 'Livello ordinale 1 (minimo) - 4 (alto), usato per confronti e ordinamenti';
COMMENT ON COLUMN nis2.categoria_rilevanza.descrizione IS 'Descrizione della categoria';

CREATE TABLE nis2.macro_area (
    codice          varchar(10)  NOT NULL,
    denominazione   varchar(100) NOT NULL,
    descrizione     text,
    ordine          smallint     NOT NULL,
    CONSTRAINT pk_macro_area PRIMARY KEY (codice),
    CONSTRAINT uq_macro_area_denominazione UNIQUE (denominazione),
    CONSTRAINT uq_macro_area_ordine UNIQUE (ordine)
);
COMMENT ON TABLE nis2.macro_area IS 'Le 10 macro-aree del modello di categorizzazione ACN in cui si collocano attività e servizi';
COMMENT ON COLUMN nis2.macro_area.codice IS 'Codice della macro-area (MA01..MA10)';
COMMENT ON COLUMN nis2.macro_area.denominazione IS 'Denominazione della macro-area';
COMMENT ON COLUMN nis2.macro_area.descrizione IS 'Descrizione sintetica';
COMMENT ON COLUMN nis2.macro_area.ordine IS 'Ordine di presentazione';

CREATE TABLE nis2.categoria_predefinita (
    macro_area_codice   varchar(10) NOT NULL,
    modello_codice      varchar(4)  NOT NULL,
    categoria_codice    varchar(10) NOT NULL,
    CONSTRAINT pk_categoria_predefinita PRIMARY KEY (macro_area_codice, modello_codice),
    CONSTRAINT fk_catpred_macro_area FOREIGN KEY (macro_area_codice)
        REFERENCES nis2.macro_area (codice),
    CONSTRAINT fk_catpred_modello FOREIGN KEY (modello_codice)
        REFERENCES nis2.modello_categorizzazione (codice),
    CONSTRAINT fk_catpred_categoria FOREIGN KEY (categoria_codice)
        REFERENCES nis2.categoria_rilevanza (codice)
);
COMMENT ON TABLE nis2.categoria_predefinita IS 'Categoria di rilevanza pre-assegnata a ciascuna macro-area per ciascun modello (Allegato 1 / Allegato 2)';
COMMENT ON COLUMN nis2.categoria_predefinita.macro_area_codice IS 'Macro-area';
COMMENT ON COLUMN nis2.categoria_predefinita.modello_codice IS 'Modello di categorizzazione applicabile';
COMMENT ON COLUMN nis2.categoria_predefinita.categoria_codice IS 'Categoria pre-assegnata dal modello';

CREATE TABLE nis2.settore (
    codice          varchar(10)  NOT NULL,
    denominazione   varchar(150) NOT NULL,
    allegato        varchar(3)   NOT NULL,
    numero          smallint     NOT NULL,
    modello_codice  varchar(4)   NOT NULL,
    CONSTRAINT pk_settore PRIMARY KEY (codice),
    CONSTRAINT uq_settore_allegato_numero UNIQUE (allegato, numero),
    CONSTRAINT ck_settore_allegato CHECK (allegato IN ('I', 'II', 'III', 'IV')),
    CONSTRAINT fk_settore_modello FOREIGN KEY (modello_codice)
        REFERENCES nis2.modello_categorizzazione (codice)
);
COMMENT ON TABLE nis2.settore IS 'Settori degli allegati I-IV del D.Lgs. 138/2024';
COMMENT ON COLUMN nis2.settore.codice IS 'Codice mnemonico del settore';
COMMENT ON COLUMN nis2.settore.denominazione IS 'Denominazione del settore';
COMMENT ON COLUMN nis2.settore.allegato IS 'Allegato del decreto NIS (I, II, III, IV)';
COMMENT ON COLUMN nis2.settore.numero IS 'Numero progressivo del settore nell''allegato';
COMMENT ON COLUMN nis2.settore.modello_codice IS 'Modello di categorizzazione ACN applicabile ai soggetti del settore';

CREATE TABLE nis2.sottosettore (
    codice          varchar(10)  NOT NULL,
    settore_codice  varchar(10)  NOT NULL,
    denominazione   varchar(150) NOT NULL,
    CONSTRAINT pk_sottosettore PRIMARY KEY (codice),
    CONSTRAINT uq_sottosettore_settore UNIQUE (settore_codice, codice),
    CONSTRAINT fk_sottosettore_settore FOREIGN KEY (settore_codice)
        REFERENCES nis2.settore (codice)
);
COMMENT ON TABLE nis2.sottosettore IS 'Sottosettori (ove previsti) dei settori NIS';
COMMENT ON COLUMN nis2.sottosettore.codice IS 'Codice mnemonico del sottosettore';
COMMENT ON COLUMN nis2.sottosettore.settore_codice IS 'Settore di appartenenza';
COMMENT ON COLUMN nis2.sottosettore.denominazione IS 'Denominazione del sottosettore';

CREATE TABLE nis2.ruolo (
    codice                  varchar(20)  NOT NULL,
    denominazione           varchar(100) NOT NULL,
    descrizione             text,
    riferimento_normativo   varchar(200),
    obbligatorio            boolean      NOT NULL DEFAULT false,
    ordine                  smallint     NOT NULL,
    CONSTRAINT pk_ruolo PRIMARY KEY (codice),
    CONSTRAINT uq_ruolo_ordine UNIQUE (ordine)
);
COMMENT ON TABLE nis2.ruolo IS 'Ruoli organizzativi rilevanti per il profilo NIS (punto di contatto, sostituto, rappresentante legale, ecc.)';
COMMENT ON COLUMN nis2.ruolo.codice IS 'Codice del ruolo';
COMMENT ON COLUMN nis2.ruolo.denominazione IS 'Denominazione del ruolo';
COMMENT ON COLUMN nis2.ruolo.descrizione IS 'Descrizione di compiti e responsabilità';
COMMENT ON COLUMN nis2.ruolo.riferimento_normativo IS 'Riferimento normativo del ruolo';
COMMENT ON COLUMN nis2.ruolo.obbligatorio IS 'Vero se ogni soggetto NIS deve avere un incarico attivo per questo ruolo';
COMMENT ON COLUMN nis2.ruolo.ordine IS 'Ordine di presentazione nel profilo';

CREATE TABLE nis2.tipo_asset (
    codice              varchar(20)  NOT NULL,
    denominazione       varchar(100) NOT NULL,
    descrizione         text,
    riferimento_fncs    varchar(30),
    CONSTRAINT pk_tipo_asset PRIMARY KEY (codice)
);
COMMENT ON TABLE nis2.tipo_asset IS 'Tipologie di asset, collegate alle sottocategorie ID.AM del Framework Nazionale';
COMMENT ON COLUMN nis2.tipo_asset.codice IS 'Codice della tipologia';
COMMENT ON COLUMN nis2.tipo_asset.denominazione IS 'Denominazione della tipologia';
COMMENT ON COLUMN nis2.tipo_asset.descrizione IS 'Descrizione ed esempi';
COMMENT ON COLUMN nis2.tipo_asset.riferimento_fncs IS 'Sottocategoria del Framework Nazionale / requisito di riferimento (es. ID.AM-01)';

CREATE TABLE nis2.livello_criticita (
    livello         smallint     NOT NULL,
    codice          varchar(10)  NOT NULL,
    denominazione   varchar(50)  NOT NULL,
    descrizione     text,
    CONSTRAINT pk_livello_criticita PRIMARY KEY (livello),
    CONSTRAINT uq_livello_criticita_codice UNIQUE (codice),
    CONSTRAINT ck_livello_criticita CHECK (livello BETWEEN 1 AND 4)
);
COMMENT ON TABLE nis2.livello_criticita IS 'Scala a 4 livelli usata per riservatezza, integrità, disponibilità degli asset e per la criticità delle forniture';
COMMENT ON COLUMN nis2.livello_criticita.livello IS 'Valore ordinale 1-4';
COMMENT ON COLUMN nis2.livello_criticita.codice IS 'Codice: BASSA, MEDIA, ALTA, CRITICA';
COMMENT ON COLUMN nis2.livello_criticita.denominazione IS 'Etichetta leggibile';
COMMENT ON COLUMN nis2.livello_criticita.descrizione IS 'Criterio di attribuzione del livello';

CREATE TABLE nis2.tipo_fornitura (
    codice          varchar(15)  NOT NULL,
    denominazione   varchar(100) NOT NULL,
    descrizione     text,
    CONSTRAINT pk_tipo_fornitura PRIMARY KEY (codice)
);
COMMENT ON TABLE nis2.tipo_fornitura IS 'Tipologie di fornitura (GV.SC-04: tipologia di fornitura nell''inventario dei fornitori)';
COMMENT ON COLUMN nis2.tipo_fornitura.codice IS 'Codice della tipologia';
COMMENT ON COLUMN nis2.tipo_fornitura.denominazione IS 'Denominazione della tipologia';
COMMENT ON COLUMN nis2.tipo_fornitura.descrizione IS 'Descrizione ed esempi';

-- =============================================================================
-- ANAGRAFICA DEL SOGGETTO NIS
-- =============================================================================

CREATE TABLE nis2.organizzazione (
    id                      bigint       GENERATED ALWAYS AS IDENTITY,
    codice_fiscale          varchar(16)  NOT NULL,
    partita_iva             varchar(11),
    denominazione           varchar(200) NOT NULL,
    tipo_soggetto           varchar(12)  NOT NULL,
    dimensione              varchar(10)  NOT NULL,
    indirizzo_sede_legale   varchar(200) NOT NULL,
    cap                     varchar(5)   NOT NULL,
    comune                  varchar(100) NOT NULL,
    provincia               varchar(2)   NOT NULL,
    domicilio_digitale      nis2.dm_email NOT NULL,
    email                   nis2.dm_email,
    telefono                varchar(30),
    data_inclusione_elenco  date,
    stato                   varchar(10)  NOT NULL DEFAULT 'ATTIVA',
    versione                integer      NOT NULL DEFAULT 1,
    creato_il               timestamptz  NOT NULL DEFAULT now(),
    modificato_il           timestamptz  NOT NULL DEFAULT now(),
    modificato_da           text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_organizzazione PRIMARY KEY (id),
    CONSTRAINT uq_organizzazione_cf UNIQUE (codice_fiscale),
    CONSTRAINT ck_organizzazione_cf CHECK (codice_fiscale ~ '^([0-9]{11}|[A-Z0-9]{16})$'),
    CONSTRAINT ck_organizzazione_piva CHECK (partita_iva ~ '^[0-9]{11}$'),
    CONSTRAINT ck_organizzazione_tipo CHECK (tipo_soggetto IN ('ESSENZIALE', 'IMPORTANTE')),
    CONSTRAINT ck_organizzazione_dimensione CHECK (dimensione IN ('GRANDE', 'MEDIA', 'PICCOLA', 'MICRO')),
    CONSTRAINT ck_organizzazione_cap CHECK (cap ~ '^[0-9]{5}$'),
    CONSTRAINT ck_organizzazione_provincia CHECK (provincia ~ '^[A-Z]{2}$'),
    CONSTRAINT ck_organizzazione_telefono CHECK (telefono ~ '^\+?[0-9 ]{6,20}$'),
    CONSTRAINT ck_organizzazione_stato CHECK (stato IN ('ATTIVA', 'CESSATA')),
    CONSTRAINT ck_organizzazione_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.organizzazione IS 'Soggetti NIS (essenziali o importanti) censiti nel registro: ogni altra informazione è riferita a un''organizzazione';
COMMENT ON COLUMN nis2.organizzazione.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.organizzazione.codice_fiscale IS 'Codice fiscale del soggetto (chiave naturale, richiesto dalla piattaforma ACN)';
COMMENT ON COLUMN nis2.organizzazione.partita_iva IS 'Partita IVA';
COMMENT ON COLUMN nis2.organizzazione.denominazione IS 'Denominazione o ragione sociale';
COMMENT ON COLUMN nis2.organizzazione.tipo_soggetto IS 'Qualificazione NIS: ESSENZIALE o IMPORTANTE';
COMMENT ON COLUMN nis2.organizzazione.dimensione IS 'Classe dimensionale (Raccomandazione 2003/361/CE)';
COMMENT ON COLUMN nis2.organizzazione.indirizzo_sede_legale IS 'Indirizzo della sede legale (via e numero civico)';
COMMENT ON COLUMN nis2.organizzazione.cap IS 'CAP della sede legale';
COMMENT ON COLUMN nis2.organizzazione.comune IS 'Comune della sede legale';
COMMENT ON COLUMN nis2.organizzazione.provincia IS 'Sigla della provincia della sede legale';
COMMENT ON COLUMN nis2.organizzazione.domicilio_digitale IS 'Domicilio digitale (PEC) del soggetto';
COMMENT ON COLUMN nis2.organizzazione.email IS 'Indirizzo di posta elettronica ordinaria funzionale';
COMMENT ON COLUMN nis2.organizzazione.telefono IS 'Numero di telefono';
COMMENT ON COLUMN nis2.organizzazione.data_inclusione_elenco IS 'Data di ricezione della comunicazione ACN di inserimento nell''elenco dei soggetti NIS';
COMMENT ON COLUMN nis2.organizzazione.stato IS 'Stato del soggetto nel registro: ATTIVA o CESSATA';
COMMENT ON COLUMN nis2.organizzazione.versione IS 'Numero di versione del record, incrementato dal trigger di versioning';
COMMENT ON COLUMN nis2.organizzazione.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.organizzazione.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.organizzazione.modificato_da IS 'Utente dell''ultima modifica';

CREATE TABLE nis2.organizzazione_settore (
    id                      bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id       bigint       NOT NULL,
    settore_codice          varchar(10)  NOT NULL,
    sottosettore_codice     varchar(10),
    principale              boolean      NOT NULL DEFAULT false,
    CONSTRAINT pk_organizzazione_settore PRIMARY KEY (id),
    CONSTRAINT fk_orgset_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE CASCADE,
    CONSTRAINT fk_orgset_settore FOREIGN KEY (settore_codice)
        REFERENCES nis2.settore (codice),
    CONSTRAINT fk_orgset_sottosettore FOREIGN KEY (settore_codice, sottosettore_codice)
        REFERENCES nis2.sottosettore (settore_codice, codice)
);
COMMENT ON TABLE nis2.organizzazione_settore IS 'Settori e sottosettori NIS in cui opera l''organizzazione (associazione N:M)';
COMMENT ON COLUMN nis2.organizzazione_settore.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.organizzazione_settore.organizzazione_id IS 'Organizzazione';
COMMENT ON COLUMN nis2.organizzazione_settore.settore_codice IS 'Settore NIS';
COMMENT ON COLUMN nis2.organizzazione_settore.sottosettore_codice IS 'Sottosettore (facoltativo); la FK composta garantisce che appartenga al settore indicato';
COMMENT ON COLUMN nis2.organizzazione_settore.principale IS 'Vero per il settore principale (al più uno per organizzazione)';

-- Unicità "logica" con sottosettore facoltativo (compatibile con PostgreSQL 14, senza NULLS NOT DISTINCT)
CREATE UNIQUE INDEX ux_orgset_settore
    ON nis2.organizzazione_settore (organizzazione_id, settore_codice, coalesce(sottosettore_codice, ''));
CREATE UNIQUE INDEX ux_orgset_principale
    ON nis2.organizzazione_settore (organizzazione_id) WHERE principale;

-- =============================================================================
-- PERSONE E RESPONSABILITÀ
-- =============================================================================

CREATE TABLE nis2.persona (
    id              bigint       GENERATED ALWAYS AS IDENTITY,
    nome            varchar(100) NOT NULL,
    cognome         varchar(100) NOT NULL,
    codice_fiscale  varchar(16),
    email           nis2.dm_email NOT NULL,
    pec             nis2.dm_email,
    telefono        varchar(30),
    qualifica       varchar(150),
    versione        integer      NOT NULL DEFAULT 1,
    creato_il       timestamptz  NOT NULL DEFAULT now(),
    modificato_il   timestamptz  NOT NULL DEFAULT now(),
    modificato_da   text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_persona PRIMARY KEY (id),
    CONSTRAINT uq_persona_cf UNIQUE (codice_fiscale),
    CONSTRAINT ck_persona_cf CHECK (codice_fiscale ~ '^[A-Z]{6}[0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{3}[A-Z]$'),
    CONSTRAINT ck_persona_telefono CHECK (telefono ~ '^\+?[0-9 ]{6,20}$'),
    CONSTRAINT ck_persona_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.persona IS 'Persone fisiche referenti (interne o di fornitori): dati personali ridotti al minimo necessario (art. 5 GDPR)';
COMMENT ON COLUMN nis2.persona.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.persona.nome IS 'Nome';
COMMENT ON COLUMN nis2.persona.cognome IS 'Cognome';
COMMENT ON COLUMN nis2.persona.codice_fiscale IS 'Codice fiscale: valorizzato solo quando richiesto (es. punto di contatto e sostituto)';
COMMENT ON COLUMN nis2.persona.email IS 'Posta elettronica, preferibilmente di servizio (univoca, senza distinzione maiuscole/minuscole)';
COMMENT ON COLUMN nis2.persona.pec IS 'Posta elettronica certificata, se disponibile';
COMMENT ON COLUMN nis2.persona.telefono IS 'Recapito telefonico di servizio';
COMMENT ON COLUMN nis2.persona.qualifica IS 'Qualifica o funzione aziendale';
COMMENT ON COLUMN nis2.persona.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.persona.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.persona.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.persona.modificato_da IS 'Utente dell''ultima modifica';

CREATE UNIQUE INDEX ux_persona_email ON nis2.persona (lower(email));

CREATE TABLE nis2.incarico (
    id                  bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id   bigint       NOT NULL,
    persona_id          bigint       NOT NULL,
    ruolo_codice        varchar(20)  NOT NULL,
    data_inizio         date         NOT NULL,
    data_fine           date,
    atto_nomina         varchar(200),
    note                text,
    versione            integer      NOT NULL DEFAULT 1,
    creato_il           timestamptz  NOT NULL DEFAULT now(),
    modificato_il       timestamptz  NOT NULL DEFAULT now(),
    modificato_da       text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_incarico PRIMARY KEY (id),
    CONSTRAINT fk_incarico_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE CASCADE,
    CONSTRAINT fk_incarico_persona FOREIGN KEY (persona_id)
        REFERENCES nis2.persona (id) ON DELETE RESTRICT,
    CONSTRAINT fk_incarico_ruolo FOREIGN KEY (ruolo_codice)
        REFERENCES nis2.ruolo (codice),
    CONSTRAINT ck_incarico_periodo CHECK (data_fine IS NULL OR data_fine >= data_inizio),
    CONSTRAINT ck_incarico_versione CHECK (versione > 0),
    CONSTRAINT ex_incarico_ruolo_unico EXCLUDE USING gist (
        organizzazione_id WITH =,
        ruolo_codice WITH =,
        (daterange(data_inizio, data_fine, '[]')) WITH &&
    ) WHERE (ruolo_codice IN ('RAPPR_LEGALE', 'PDC', 'SPDC')),
    CONSTRAINT ex_incarico_pdc_distinti EXCLUDE USING gist (
        organizzazione_id WITH =,
        persona_id WITH =,
        (daterange(data_inizio, data_fine, '[]')) WITH &&
    ) WHERE (ruolo_codice IN ('PDC', 'SPDC')),
    CONSTRAINT ex_incarico_duplicato EXCLUDE USING gist (
        organizzazione_id WITH =,
        persona_id WITH =,
        ruolo_codice WITH =,
        (daterange(data_inizio, data_fine, '[]')) WITH &&
    )
);
COMMENT ON TABLE nis2.incarico IS 'Responsabilità organizzative: associazione ternaria persona-organizzazione-ruolo con periodo di validità (storicizzata)';
COMMENT ON COLUMN nis2.incarico.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.incarico.organizzazione_id IS 'Organizzazione presso cui è conferito l''incarico';
COMMENT ON COLUMN nis2.incarico.persona_id IS 'Persona incaricata';
COMMENT ON COLUMN nis2.incarico.ruolo_codice IS 'Ruolo ricoperto';
COMMENT ON COLUMN nis2.incarico.data_inizio IS 'Data di inizio validità (inclusa)';
COMMENT ON COLUMN nis2.incarico.data_fine IS 'Data di fine validità (inclusa); NULL = incarico in corso';
COMMENT ON COLUMN nis2.incarico.atto_nomina IS 'Estremi dell''atto di nomina o della delega del rappresentante legale';
COMMENT ON COLUMN nis2.incarico.note IS 'Note';
COMMENT ON COLUMN nis2.incarico.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.incarico.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.incarico.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.incarico.modificato_da IS 'Utente dell''ultima modifica';
COMMENT ON CONSTRAINT ex_incarico_ruolo_unico ON nis2.incarico IS 'Rappresentante legale, punto di contatto e sostituto: un solo titolare per periodo';
COMMENT ON CONSTRAINT ex_incarico_pdc_distinti ON nis2.incarico IS 'Il sostituto deve essere una persona diversa dal punto di contatto nello stesso periodo';

-- =============================================================================
-- ASSET E SERVIZI
-- =============================================================================

CREATE TABLE nis2.asset (
    id                      bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id       bigint       NOT NULL,
    codice                  varchar(30)  NOT NULL,
    denominazione           varchar(200) NOT NULL,
    descrizione             text,
    tipo_asset_codice       varchar(20)  NOT NULL,
    riservatezza            smallint     NOT NULL,
    integrita               smallint     NOT NULL,
    disponibilita           smallint     NOT NULL,
    identificativo_tecnico  varchar(255),
    ubicazione              varchar(200),
    ambiente                varchar(20)  NOT NULL DEFAULT 'PRODUZIONE',
    responsabile_id         bigint,
    stato                   varchar(15)  NOT NULL DEFAULT 'ATTIVO',
    data_attivazione        date,
    data_dismissione        date,
    versione                integer      NOT NULL DEFAULT 1,
    creato_il               timestamptz  NOT NULL DEFAULT now(),
    modificato_il           timestamptz  NOT NULL DEFAULT now(),
    modificato_da           text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_asset PRIMARY KEY (id),
    CONSTRAINT uq_asset_codice UNIQUE (organizzazione_id, codice),
    CONSTRAINT fk_asset_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT,
    CONSTRAINT fk_asset_tipo FOREIGN KEY (tipo_asset_codice)
        REFERENCES nis2.tipo_asset (codice),
    CONSTRAINT fk_asset_riservatezza FOREIGN KEY (riservatezza)
        REFERENCES nis2.livello_criticita (livello),
    CONSTRAINT fk_asset_integrita FOREIGN KEY (integrita)
        REFERENCES nis2.livello_criticita (livello),
    CONSTRAINT fk_asset_disponibilita FOREIGN KEY (disponibilita)
        REFERENCES nis2.livello_criticita (livello),
    CONSTRAINT fk_asset_responsabile FOREIGN KEY (responsabile_id)
        REFERENCES nis2.persona (id) ON DELETE RESTRICT,
    CONSTRAINT ck_asset_ambiente CHECK (ambiente IN ('PRODUZIONE', 'COLLAUDO', 'SVILUPPO', 'DISASTER_RECOVERY')),
    CONSTRAINT ck_asset_stato CHECK (stato IN ('ATTIVO', 'IN_DISMISSIONE', 'DISMESSO')),
    CONSTRAINT ck_asset_date CHECK (data_dismissione IS NULL OR data_attivazione IS NULL OR data_dismissione >= data_attivazione),
    CONSTRAINT ck_asset_dismesso CHECK (stato <> 'DISMESSO' OR data_dismissione IS NOT NULL),
    CONSTRAINT ck_asset_responsabile_critico CHECK (GREATEST(riservatezza, integrita, disponibilita) < 3 OR responsabile_id IS NOT NULL),
    CONSTRAINT ck_asset_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.asset IS 'Inventario degli asset (hardware, software, dati, reti, servizi di terzi, IP e domini) - misure ID.AM';
COMMENT ON COLUMN nis2.asset.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.asset.organizzazione_id IS 'Organizzazione titolare dell''asset (non modificabile dopo l''inserimento)';
COMMENT ON COLUMN nis2.asset.codice IS 'Codice inventariale, univoco nell''organizzazione';
COMMENT ON COLUMN nis2.asset.denominazione IS 'Denominazione dell''asset';
COMMENT ON COLUMN nis2.asset.descrizione IS 'Descrizione e funzione svolta';
COMMENT ON COLUMN nis2.asset.tipo_asset_codice IS 'Tipologia di asset';
COMMENT ON COLUMN nis2.asset.riservatezza IS 'Impatto della perdita di riservatezza (1-4)';
COMMENT ON COLUMN nis2.asset.integrita IS 'Impatto della perdita di integrità (1-4)';
COMMENT ON COLUMN nis2.asset.disponibilita IS 'Impatto della perdita di disponibilità (1-4)';
COMMENT ON COLUMN nis2.asset.identificativo_tecnico IS 'Identificativo tecnico: hostname, numero di serie, blocco IP in notazione CIDR, nome di dominio';
COMMENT ON COLUMN nis2.asset.ubicazione IS 'Sede, data center o regione cloud';
COMMENT ON COLUMN nis2.asset.ambiente IS 'Ambiente: PRODUZIONE, COLLAUDO, SVILUPPO, DISASTER_RECOVERY';
COMMENT ON COLUMN nis2.asset.responsabile_id IS 'Responsabile (owner) dell''asset; obbligatorio se criticità dichiarata >= 3';
COMMENT ON COLUMN nis2.asset.stato IS 'Ciclo di vita: ATTIVO, IN_DISMISSIONE, DISMESSO';
COMMENT ON COLUMN nis2.asset.data_attivazione IS 'Data di messa in esercizio';
COMMENT ON COLUMN nis2.asset.data_dismissione IS 'Data di dismissione (obbligatoria se DISMESSO)';
COMMENT ON COLUMN nis2.asset.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.asset.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.asset.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.asset.modificato_da IS 'Utente dell''ultima modifica';

CREATE TABLE nis2.servizio (
    id                      bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id       bigint       NOT NULL,
    codice                  varchar(30)  NOT NULL,
    denominazione           varchar(200) NOT NULL,
    descrizione             text         NOT NULL,
    macro_area_codice       varchar(10)  NOT NULL,
    categoria_codice        varchar(10)  NOT NULL,
    motivazione_scostamento text,
    ambito                  varchar(8)   NOT NULL,
    soggetto_perimetro      boolean      NOT NULL DEFAULT false,
    responsabile_id         bigint       NOT NULL,
    rto_ore                 integer,
    rpo_ore                 integer,
    stato                   varchar(10)  NOT NULL DEFAULT 'ATTIVO',
    versione                integer      NOT NULL DEFAULT 1,
    creato_il               timestamptz  NOT NULL DEFAULT now(),
    modificato_il           timestamptz  NOT NULL DEFAULT now(),
    modificato_da           text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_servizio PRIMARY KEY (id),
    CONSTRAINT uq_servizio_codice UNIQUE (organizzazione_id, codice),
    CONSTRAINT fk_servizio_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT,
    CONSTRAINT fk_servizio_macro_area FOREIGN KEY (macro_area_codice)
        REFERENCES nis2.macro_area (codice),
    CONSTRAINT fk_servizio_categoria FOREIGN KEY (categoria_codice)
        REFERENCES nis2.categoria_rilevanza (codice),
    CONSTRAINT fk_servizio_responsabile FOREIGN KEY (responsabile_id)
        REFERENCES nis2.persona (id) ON DELETE RESTRICT,
    CONSTRAINT ck_servizio_ambito CHECK (ambito IN ('INTERNO', 'ESTERNO')),
    CONSTRAINT ck_servizio_stato CHECK (stato IN ('ATTIVO', 'SOSPESO', 'CESSATO')),
    CONSTRAINT ck_servizio_perimetro CHECK (NOT soggetto_perimetro OR categoria_codice = 'ALTO'),
    CONSTRAINT ck_servizio_rto CHECK (rto_ore IS NULL OR rto_ore >= 0),
    CONSTRAINT ck_servizio_rpo CHECK (rpo_ore IS NULL OR rpo_ore >= 0),
    CONSTRAINT ck_servizio_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.servizio IS 'Attività svolte e servizi erogati, con macro-area e categoria di rilevanza (elenco categorizzato, art. 30 D.Lgs. 138/2024)';
COMMENT ON COLUMN nis2.servizio.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.servizio.organizzazione_id IS 'Organizzazione che svolge l''attività o eroga il servizio (non modificabile)';
COMMENT ON COLUMN nis2.servizio.codice IS 'Codice del servizio, univoco nell''organizzazione';
COMMENT ON COLUMN nis2.servizio.denominazione IS 'Denominazione dell''attività o del servizio';
COMMENT ON COLUMN nis2.servizio.descrizione IS 'Descrizione dell''attività o del servizio (richiesta dal modello ACN)';
COMMENT ON COLUMN nis2.servizio.macro_area_codice IS 'Macro-area del modello di categorizzazione';
COMMENT ON COLUMN nis2.servizio.categoria_codice IS 'Categoria di rilevanza attribuita';
COMMENT ON COLUMN nis2.servizio.motivazione_scostamento IS 'Motivazione obbligatoria se la categoria differisce da quella pre-assegnata alla macro-area';
COMMENT ON COLUMN nis2.servizio.ambito IS 'INTERNO (attività svolta internamente) o ESTERNO (servizio erogato a terzi)';
COMMENT ON COLUMN nis2.servizio.soggetto_perimetro IS 'Vero se soggetto al Perimetro di sicurezza nazionale cibernetica: impatto alto ed escluso dall''elenco';
COMMENT ON COLUMN nis2.servizio.responsabile_id IS 'Responsabile (owner) del servizio';
COMMENT ON COLUMN nis2.servizio.rto_ore IS 'Recovery Time Objective in ore (da Business Impact Analysis)';
COMMENT ON COLUMN nis2.servizio.rpo_ore IS 'Recovery Point Objective in ore (da Business Impact Analysis)';
COMMENT ON COLUMN nis2.servizio.stato IS 'Stato: ATTIVO, SOSPESO, CESSATO';
COMMENT ON COLUMN nis2.servizio.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.servizio.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.servizio.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.servizio.modificato_da IS 'Utente dell''ultima modifica';

CREATE TABLE nis2.servizio_asset (
    id              bigint       GENERATED ALWAYS AS IDENTITY,
    servizio_id     bigint       NOT NULL,
    asset_id        bigint       NOT NULL,
    tipo_supporto   varchar(10)  NOT NULL DEFAULT 'PRIMARIO',
    note            text,
    CONSTRAINT pk_servizio_asset PRIMARY KEY (id),
    CONSTRAINT uq_servizio_asset UNIQUE (servizio_id, asset_id),
    CONSTRAINT fk_servasset_servizio FOREIGN KEY (servizio_id)
        REFERENCES nis2.servizio (id) ON DELETE CASCADE,
    CONSTRAINT fk_servasset_asset FOREIGN KEY (asset_id)
        REFERENCES nis2.asset (id) ON DELETE CASCADE,
    CONSTRAINT ck_servasset_tipo CHECK (tipo_supporto IN ('PRIMARIO', 'SECONDARIO'))
);
COMMENT ON TABLE nis2.servizio_asset IS 'Asset che supportano direttamente un servizio (associazione N:M)';
COMMENT ON COLUMN nis2.servizio_asset.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.servizio_asset.servizio_id IS 'Servizio supportato';
COMMENT ON COLUMN nis2.servizio_asset.asset_id IS 'Asset di supporto (stessa organizzazione del servizio)';
COMMENT ON COLUMN nis2.servizio_asset.tipo_supporto IS 'PRIMARIO (indispensabile) o SECONDARIO';
COMMENT ON COLUMN nis2.servizio_asset.note IS 'Note';

CREATE TABLE nis2.dipendenza_asset (
    id                  bigint       GENERATED ALWAYS AS IDENTITY,
    asset_id            bigint       NOT NULL,
    asset_richiesto_id  bigint       NOT NULL,
    tipo_dipendenza     varchar(15)  NOT NULL,
    note                text,
    CONSTRAINT pk_dipendenza_asset PRIMARY KEY (id),
    CONSTRAINT uq_dipendenza_asset UNIQUE (asset_id, asset_richiesto_id, tipo_dipendenza),
    CONSTRAINT fk_dipasset_asset FOREIGN KEY (asset_id)
        REFERENCES nis2.asset (id) ON DELETE CASCADE,
    CONSTRAINT fk_dipasset_richiesto FOREIGN KEY (asset_richiesto_id)
        REFERENCES nis2.asset (id) ON DELETE CASCADE,
    CONSTRAINT ck_dipasset_no_self CHECK (asset_id <> asset_richiesto_id),
    CONSTRAINT ck_dipasset_tipo CHECK (tipo_dipendenza IN ('HOSTING', 'RETE', 'DATI', 'AUTENTICAZIONE', 'BACKUP', 'ALIMENTAZIONE', 'APPLICATIVA'))
);
COMMENT ON TABLE nis2.dipendenza_asset IS 'Dipendenze tecniche tra asset (grafo orientato aciclico): asset_id dipende da asset_richiesto_id';
COMMENT ON COLUMN nis2.dipendenza_asset.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.dipendenza_asset.asset_id IS 'Asset dipendente';
COMMENT ON COLUMN nis2.dipendenza_asset.asset_richiesto_id IS 'Asset da cui dipende (stessa organizzazione)';
COMMENT ON COLUMN nis2.dipendenza_asset.tipo_dipendenza IS 'Natura della dipendenza: HOSTING, RETE, DATI, AUTENTICAZIONE, BACKUP, ALIMENTAZIONE, APPLICATIVA';
COMMENT ON COLUMN nis2.dipendenza_asset.note IS 'Note';

-- =============================================================================
-- TERZE PARTI (catena di approvvigionamento - GV.SC)
-- =============================================================================

CREATE TABLE nis2.fornitore (
    id                          bigint       GENERATED ALWAYS AS IDENTITY,
    denominazione               varchar(200) NOT NULL,
    identificativo_fiscale      varchar(20)  NOT NULL,
    paese                       varchar(2)   NOT NULL DEFAULT 'IT',
    sito_web                    varchar(200),
    email                       nis2.dm_email,
    certificazione_iso27001     boolean      NOT NULL DEFAULT false,
    versione                    integer      NOT NULL DEFAULT 1,
    creato_il                   timestamptz  NOT NULL DEFAULT now(),
    modificato_il               timestamptz  NOT NULL DEFAULT now(),
    modificato_da               text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_fornitore PRIMARY KEY (id),
    CONSTRAINT uq_fornitore_identificativo UNIQUE (paese, identificativo_fiscale),
    CONSTRAINT ck_fornitore_paese CHECK (paese ~ '^[A-Z]{2}$'),
    CONSTRAINT ck_fornitore_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.fornitore IS 'Anagrafica dei fornitori terzi, condivisa tra le organizzazioni del registro';
COMMENT ON COLUMN nis2.fornitore.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.fornitore.denominazione IS 'Ragione sociale';
COMMENT ON COLUMN nis2.fornitore.identificativo_fiscale IS 'Partita IVA o identificativo fiscale estero';
COMMENT ON COLUMN nis2.fornitore.paese IS 'Paese della sede (ISO 3166-1 alpha-2)';
COMMENT ON COLUMN nis2.fornitore.sito_web IS 'Sito web istituzionale';
COMMENT ON COLUMN nis2.fornitore.email IS 'Indirizzo generico del fornitore';
COMMENT ON COLUMN nis2.fornitore.certificazione_iso27001 IS 'Vero se il fornitore dichiara una certificazione ISO/IEC 27001 in corso di validità';
COMMENT ON COLUMN nis2.fornitore.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.fornitore.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.fornitore.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.fornitore.modificato_da IS 'Utente dell''ultima modifica';

CREATE TABLE nis2.contratto_fornitura (
    id                      bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id       bigint       NOT NULL,
    fornitore_id            bigint       NOT NULL,
    codice                  varchar(30)  NOT NULL,
    oggetto                 varchar(300) NOT NULL,
    tipo_fornitura_codice   varchar(15)  NOT NULL,
    criticita               smallint     NOT NULL,
    data_inizio             date         NOT NULL,
    data_fine               date,
    clausole_sicurezza      boolean      NOT NULL DEFAULT false,
    localizzazione_dati     varchar(2),
    referente_fornitore_id  bigint       NOT NULL,
    referente_interno_id    bigint,
    versione                integer      NOT NULL DEFAULT 1,
    creato_il               timestamptz  NOT NULL DEFAULT now(),
    modificato_il           timestamptz  NOT NULL DEFAULT now(),
    modificato_da           text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    CONSTRAINT pk_contratto_fornitura PRIMARY KEY (id),
    CONSTRAINT uq_contratto_codice UNIQUE (organizzazione_id, codice),
    CONSTRAINT fk_contratto_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT,
    CONSTRAINT fk_contratto_fornitore FOREIGN KEY (fornitore_id)
        REFERENCES nis2.fornitore (id) ON DELETE RESTRICT,
    CONSTRAINT fk_contratto_tipo FOREIGN KEY (tipo_fornitura_codice)
        REFERENCES nis2.tipo_fornitura (codice),
    CONSTRAINT fk_contratto_criticita FOREIGN KEY (criticita)
        REFERENCES nis2.livello_criticita (livello),
    CONSTRAINT fk_contratto_ref_fornitore FOREIGN KEY (referente_fornitore_id)
        REFERENCES nis2.persona (id) ON DELETE RESTRICT,
    CONSTRAINT fk_contratto_ref_interno FOREIGN KEY (referente_interno_id)
        REFERENCES nis2.persona (id) ON DELETE RESTRICT,
    CONSTRAINT ck_contratto_periodo CHECK (data_fine IS NULL OR data_fine >= data_inizio),
    CONSTRAINT ck_contratto_localizzazione CHECK (localizzazione_dati ~ '^[A-Z]{2}$'),
    CONSTRAINT ck_contratto_versione CHECK (versione > 0)
);
COMMENT ON TABLE nis2.contratto_fornitura IS 'Forniture (contratti) tra un''organizzazione e un fornitore: inventario GV.SC-04 e servizi dei fornitori ID.AM-04';
COMMENT ON COLUMN nis2.contratto_fornitura.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.contratto_fornitura.organizzazione_id IS 'Organizzazione committente (non modificabile)';
COMMENT ON COLUMN nis2.contratto_fornitura.fornitore_id IS 'Fornitore';
COMMENT ON COLUMN nis2.contratto_fornitura.codice IS 'Codice o numero del contratto, univoco nell''organizzazione';
COMMENT ON COLUMN nis2.contratto_fornitura.oggetto IS 'Oggetto della fornitura';
COMMENT ON COLUMN nis2.contratto_fornitura.tipo_fornitura_codice IS 'Tipologia di fornitura';
COMMENT ON COLUMN nis2.contratto_fornitura.criticita IS 'Criticità della fornitura per la sicurezza (1-4), usata per la prioritizzazione dei fornitori';
COMMENT ON COLUMN nis2.contratto_fornitura.data_inizio IS 'Data di decorrenza';
COMMENT ON COLUMN nis2.contratto_fornitura.data_fine IS 'Data di scadenza; NULL = tempo indeterminato';
COMMENT ON COLUMN nis2.contratto_fornitura.clausole_sicurezza IS 'Vero se il contratto contiene requisiti di sicurezza (GV.SC-05)';
COMMENT ON COLUMN nis2.contratto_fornitura.localizzazione_dati IS 'Paese in cui sono trattati i dati (ISO 3166-1 alpha-2), rilevante per i trasferimenti extra SEE';
COMMENT ON COLUMN nis2.contratto_fornitura.referente_fornitore_id IS 'Referente della fornitura presso il fornitore (estremi di contatto richiesti da GV.SC-04)';
COMMENT ON COLUMN nis2.contratto_fornitura.referente_interno_id IS 'Referente interno del contratto';
COMMENT ON COLUMN nis2.contratto_fornitura.versione IS 'Numero di versione del record';
COMMENT ON COLUMN nis2.contratto_fornitura.creato_il IS 'Istante di creazione del record';
COMMENT ON COLUMN nis2.contratto_fornitura.modificato_il IS 'Istante dell''ultima modifica';
COMMENT ON COLUMN nis2.contratto_fornitura.modificato_da IS 'Utente dell''ultima modifica';

CREATE TABLE nis2.asset_fornitura (
    id                  bigint       GENERATED ALWAYS AS IDENTITY,
    asset_id            bigint       NOT NULL,
    contratto_id        bigint       NOT NULL,
    ruolo_fornitore     varchar(15)  NOT NULL,
    note                text,
    CONSTRAINT pk_asset_fornitura PRIMARY KEY (id),
    CONSTRAINT uq_asset_fornitura UNIQUE (asset_id, contratto_id, ruolo_fornitore),
    CONSTRAINT fk_assetforn_asset FOREIGN KEY (asset_id)
        REFERENCES nis2.asset (id) ON DELETE CASCADE,
    CONSTRAINT fk_assetforn_contratto FOREIGN KEY (contratto_id)
        REFERENCES nis2.contratto_fornitura (id) ON DELETE CASCADE,
    CONSTRAINT ck_assetforn_ruolo CHECK (ruolo_fornitore IN ('EROGAZIONE', 'HOSTING', 'MANUTENZIONE', 'GESTIONE', 'SVILUPPO', 'LICENZA'))
);
COMMENT ON TABLE nis2.asset_fornitura IS 'Dipendenza di un asset da una fornitura di terza parte (associazione N:M)';
COMMENT ON COLUMN nis2.asset_fornitura.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.asset_fornitura.asset_id IS 'Asset coinvolto';
COMMENT ON COLUMN nis2.asset_fornitura.contratto_id IS 'Contratto di fornitura (stessa organizzazione dell''asset)';
COMMENT ON COLUMN nis2.asset_fornitura.ruolo_fornitore IS 'Ruolo del fornitore rispetto all''asset: EROGAZIONE, HOSTING, MANUTENZIONE, GESTIONE, SVILUPPO, LICENZA';
COMMENT ON COLUMN nis2.asset_fornitura.note IS 'Note';

-- =============================================================================
-- VERSIONING DEI PROFILI E STORICO DELLE MODIFICHE
-- =============================================================================

CREATE TABLE nis2.profilo_acn (
    id                  bigint       GENERATED ALWAYS AS IDENTITY,
    organizzazione_id   bigint       NOT NULL,
    tipo_comunicazione  varchar(25)  NOT NULL,
    anno_riferimento    smallint     NOT NULL,
    numero_versione     integer      NOT NULL,
    data_riferimento    date         NOT NULL,
    stato               varchar(10)  NOT NULL DEFAULT 'BOZZA',
    contenuto_csv       text         NOT NULL,
    impronta_sha256     varchar(64)  NOT NULL,
    numero_righe        integer      NOT NULL,
    note                text,
    generato_il         timestamptz  NOT NULL DEFAULT now(),
    generato_da         text         NOT NULL DEFAULT nis2.fn_utente_corrente(),
    validato_il         timestamptz,
    inviato_il          timestamptz,
    protocollo_acn      varchar(50),
    CONSTRAINT pk_profilo_acn PRIMARY KEY (id),
    CONSTRAINT uq_profilo_versione UNIQUE (organizzazione_id, tipo_comunicazione, anno_riferimento, numero_versione),
    CONSTRAINT fk_profilo_organizzazione FOREIGN KEY (organizzazione_id)
        REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT,
    CONSTRAINT ck_profilo_tipo CHECK (tipo_comunicazione IN ('PROFILO_COMPLETO', 'AGGIORNAMENTO_ANNUALE', 'CATEGORIZZAZIONE')),
    CONSTRAINT ck_profilo_stato CHECK (stato IN ('BOZZA', 'VALIDATO', 'INVIATO')),
    CONSTRAINT ck_profilo_anno CHECK (anno_riferimento BETWEEN 2024 AND 2100),
    CONSTRAINT ck_profilo_numero_versione CHECK (numero_versione > 0),
    CONSTRAINT ck_profilo_impronta CHECK (impronta_sha256 ~ '^[0-9a-f]{64}$'),
    CONSTRAINT ck_profilo_validazione CHECK ((stato = 'BOZZA') = (validato_il IS NULL)),
    CONSTRAINT ck_profilo_invio CHECK ((stato = 'INVIATO') = (inviato_il IS NOT NULL))
);
COMMENT ON TABLE nis2.profilo_acn IS 'Snapshot versionati e immutabili dei profili generati (CSV) con impronta SHA-256, per accountability verso ACN';
COMMENT ON COLUMN nis2.profilo_acn.id IS 'Identificativo surrogato';
COMMENT ON COLUMN nis2.profilo_acn.organizzazione_id IS 'Organizzazione a cui si riferisce il profilo';
COMMENT ON COLUMN nis2.profilo_acn.tipo_comunicazione IS 'PROFILO_COMPLETO, AGGIORNAMENTO_ANNUALE (art. 7) o CATEGORIZZAZIONE (art. 30)';
COMMENT ON COLUMN nis2.profilo_acn.anno_riferimento IS 'Anno della finestra di comunicazione';
COMMENT ON COLUMN nis2.profilo_acn.numero_versione IS 'Progressivo della versione per organizzazione, tipo e anno';
COMMENT ON COLUMN nis2.profilo_acn.data_riferimento IS 'Data alla quale sono stati estratti i dati';
COMMENT ON COLUMN nis2.profilo_acn.stato IS 'Workflow: BOZZA -> VALIDATO -> INVIATO';
COMMENT ON COLUMN nis2.profilo_acn.contenuto_csv IS 'Documento CSV generato da fn_profilo_acn_csv';
COMMENT ON COLUMN nis2.profilo_acn.impronta_sha256 IS 'Impronta SHA-256 del contenuto, per verificarne l''integrità';
COMMENT ON COLUMN nis2.profilo_acn.numero_righe IS 'Numero di righe dati (intestazione esclusa)';
COMMENT ON COLUMN nis2.profilo_acn.note IS 'Note';
COMMENT ON COLUMN nis2.profilo_acn.generato_il IS 'Istante di generazione';
COMMENT ON COLUMN nis2.profilo_acn.generato_da IS 'Utente che ha generato lo snapshot';
COMMENT ON COLUMN nis2.profilo_acn.validato_il IS 'Istante della validazione (controlli di qualità superati)';
COMMENT ON COLUMN nis2.profilo_acn.inviato_il IS 'Istante di registrazione dell''invio ad ACN';
COMMENT ON COLUMN nis2.profilo_acn.protocollo_acn IS 'Estremi della ricevuta o del protocollo della piattaforma ACN';

CREATE TABLE nis2.storico_modifiche (
    id                  bigint       GENERATED ALWAYS AS IDENTITY,
    tabella             varchar(63)  NOT NULL,
    record_id           bigint       NOT NULL,
    organizzazione_id   bigint,
    operazione          char(1)      NOT NULL,
    versione            integer,
    dati_precedenti     jsonb,
    dati_nuovi          jsonb,
    campi_modificati    text[],
    utente              text         NOT NULL,
    istante             timestamptz  NOT NULL DEFAULT clock_timestamp(),
    id_transazione      bigint       NOT NULL DEFAULT txid_current(),
    CONSTRAINT pk_storico_modifiche PRIMARY KEY (id),
    CONSTRAINT ck_storico_operazione CHECK (operazione IN ('I', 'U', 'D')),
    CONSTRAINT ck_storico_dati CHECK (
        (operazione = 'I' AND dati_precedenti IS NULL AND dati_nuovi IS NOT NULL) OR
        (operazione = 'U' AND dati_precedenti IS NOT NULL AND dati_nuovi IS NOT NULL) OR
        (operazione = 'D' AND dati_precedenti IS NOT NULL AND dati_nuovi IS NULL)
    )
);
COMMENT ON TABLE nis2.storico_modifiche IS 'Registro append-only di tutte le modifiche (audit trail e ricostruzione dello stato a una data)';
COMMENT ON COLUMN nis2.storico_modifiche.id IS 'Identificativo progressivo';
COMMENT ON COLUMN nis2.storico_modifiche.tabella IS 'Tabella modificata';
COMMENT ON COLUMN nis2.storico_modifiche.record_id IS 'Identificativo del record modificato';
COMMENT ON COLUMN nis2.storico_modifiche.organizzazione_id IS 'Organizzazione interessata (senza FK: lo storico sopravvive alla cancellazione)';
COMMENT ON COLUMN nis2.storico_modifiche.operazione IS 'I = inserimento, U = modifica, D = cancellazione';
COMMENT ON COLUMN nis2.storico_modifiche.versione IS 'Versione del record dopo l''operazione (prima, per le cancellazioni)';
COMMENT ON COLUMN nis2.storico_modifiche.dati_precedenti IS 'Immagine del record prima dell''operazione (JSONB)';
COMMENT ON COLUMN nis2.storico_modifiche.dati_nuovi IS 'Immagine del record dopo l''operazione (JSONB)';
COMMENT ON COLUMN nis2.storico_modifiche.campi_modificati IS 'Elenco dei campi effettivamente variati (solo modifiche)';
COMMENT ON COLUMN nis2.storico_modifiche.utente IS 'Utente che ha eseguito l''operazione';
COMMENT ON COLUMN nis2.storico_modifiche.istante IS 'Istante effettivo dell''operazione (clock_timestamp)';
COMMENT ON COLUMN nis2.storico_modifiche.id_transazione IS 'Identificativo della transazione, per raggruppare modifiche correlate';
