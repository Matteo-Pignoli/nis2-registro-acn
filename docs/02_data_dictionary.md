# Data dictionary

> Documento **generato automaticamente** da `tools/genera_documentazione.py` a partire da
> `sql/01_schema.sql`, `sql/02_indici.sql` e `sql/03_trigger.sql` (commenti `COMMENT ON`
> compresi): non modificarlo a mano. Le stesse descrizioni sono consultabili nel database
> con `\d+ nis2.<tabella>` o interrogando `pg_description`.

Legenda: **PK** chiave primaria, **FK** chiave esterna, **UQ** vincolo di unicità,
**Null** = la colonna ammette valori nulli.

Lo schema `nis2` contiene **24 tabelle** e **201 colonne**.

## Indice

- **Versioning degli script**: [`versione_schema`](#versione_schema)
- **Tabelle di dominio (valori normativi)**: [`modello_categorizzazione`](#modello_categorizzazione), [`categoria_rilevanza`](#categoria_rilevanza), [`macro_area`](#macro_area), [`categoria_predefinita`](#categoria_predefinita), [`settore`](#settore), [`sottosettore`](#sottosettore), [`ruolo`](#ruolo), [`tipo_asset`](#tipo_asset), [`livello_criticita`](#livello_criticita), [`tipo_fornitura`](#tipo_fornitura)
- **Anagrafica del soggetto NIS**: [`organizzazione`](#organizzazione), [`organizzazione_settore`](#organizzazione_settore)
- **Persone e responsabilità**: [`persona`](#persona), [`incarico`](#incarico)
- **Asset e servizi**: [`asset`](#asset), [`servizio`](#servizio), [`servizio_asset`](#servizio_asset), [`dipendenza_asset`](#dipendenza_asset)
- **Terze parti**: [`fornitore`](#fornitore), [`contratto_fornitura`](#contratto_fornitura), [`asset_fornitura`](#asset_fornitura)
- **Profili e storico**: [`profilo_acn`](#profilo_acn), [`storico_modifiche`](#storico_modifiche)

## Versioning degli script

### versione_schema

Registro delle versioni dello schema applicate (migrazioni)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `versione` | varchar(20) |  |  | PK | Numero di versione semantica dello schema (es. 1.0.0) |
| `descrizione` | text |  |  |  | Descrizione delle modifiche introdotte |
| `script` | varchar(100) |  |  |  | Script che ha applicato la versione |
| `applicata_il` | timestamptz |  | now() |  | Istante di applicazione |
| `applicata_da` | text |  | nis2.fn_utente_corrente() |  | Utente che ha applicato la versione |

## Tabelle di dominio (valori normativi)

### modello_categorizzazione

Modelli di categorizzazione ACN (Allegato 1 e Allegato 2 della Determinazione 155238/2026)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(4) |  |  | PK | Codice del modello: ALL1 o ALL2 |
| `denominazione` | varchar(100) |  |  |  | Denominazione del modello |
| `riferimento` | varchar(200) |  |  |  | Riferimento normativo e ambito di applicazione |

### categoria_rilevanza

Categorie di rilevanza di attività e servizi (impatto minimo, basso, medio, alto)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(10) |  |  | PK | Codice della categoria: MINIMO, BASSO, MEDIO, ALTO |
| `denominazione` | varchar(50) |  |  |  | Denominazione ufficiale (es. Impatto alto) |
| `livello` | smallint |  |  | UQ | Livello ordinale 1 (minimo) - 4 (alto), usato per confronti e ordinamenti |
| `descrizione` | text | sì |  |  | Descrizione della categoria |

**Vincoli**

- `uq_categoria_rilevanza_livello` (UNIQUE): `UNIQUE (livello)`
- `ck_categoria_rilevanza_livello` (CHECK): `CHECK (livello BETWEEN 1 AND 4)`

### macro_area

Le 10 macro-aree del modello di categorizzazione ACN in cui si collocano attività e servizi

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(10) |  |  | PK | Codice della macro-area (MA01..MA10) |
| `denominazione` | varchar(100) |  |  | UQ | Denominazione della macro-area |
| `descrizione` | text | sì |  |  | Descrizione sintetica |
| `ordine` | smallint |  |  | UQ | Ordine di presentazione |

**Vincoli**

- `uq_macro_area_denominazione` (UNIQUE): `UNIQUE (denominazione)`
- `uq_macro_area_ordine` (UNIQUE): `UNIQUE (ordine)`

### categoria_predefinita

Categoria di rilevanza pre-assegnata a ciascuna macro-area per ciascun modello (Allegato 1 / Allegato 2)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `macro_area_codice` | varchar(10) |  |  | PK, FK → macro_area | Macro-area |
| `modello_codice` | varchar(4) |  |  | PK, FK → modello_categorizzazione | Modello di categorizzazione applicabile |
| `categoria_codice` | varchar(10) |  |  | FK → categoria_rilevanza | Categoria pre-assegnata dal modello |

**Vincoli**

- `fk_catpred_macro_area` (FK): `FOREIGN KEY (macro_area_codice) REFERENCES nis2.macro_area (codice)`
- `fk_catpred_modello` (FK): `FOREIGN KEY (modello_codice) REFERENCES nis2.modello_categorizzazione (codice)`
- `fk_catpred_categoria` (FK): `FOREIGN KEY (categoria_codice) REFERENCES nis2.categoria_rilevanza (codice)`

### settore

Settori degli allegati I-IV del D.Lgs. 138/2024

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(10) |  |  | PK | Codice mnemonico del settore |
| `denominazione` | varchar(150) |  |  |  | Denominazione del settore |
| `allegato` | varchar(3) |  |  | UQ | Allegato del decreto NIS (I, II, III, IV) |
| `numero` | smallint |  |  | UQ | Numero progressivo del settore nell'allegato |
| `modello_codice` | varchar(4) |  |  | FK → modello_categorizzazione | Modello di categorizzazione ACN applicabile ai soggetti del settore |

**Vincoli**

- `uq_settore_allegato_numero` (UNIQUE): `UNIQUE (allegato, numero)`
- `ck_settore_allegato` (CHECK): `CHECK (allegato IN ('I', 'II', 'III', 'IV'))`
- `fk_settore_modello` (FK): `FOREIGN KEY (modello_codice) REFERENCES nis2.modello_categorizzazione (codice)`

### sottosettore

Sottosettori (ove previsti) dei settori NIS

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(10) |  |  | PK, UQ | Codice mnemonico del sottosettore |
| `settore_codice` | varchar(10) |  |  | FK → settore, UQ | Settore di appartenenza |
| `denominazione` | varchar(150) |  |  |  | Denominazione del sottosettore |

**Vincoli**

- `uq_sottosettore_settore` (UNIQUE): `UNIQUE (settore_codice, codice)`
- `fk_sottosettore_settore` (FK): `FOREIGN KEY (settore_codice) REFERENCES nis2.settore (codice)`

### ruolo

Ruoli organizzativi rilevanti per il profilo NIS (punto di contatto, sostituto, rappresentante legale, ecc.)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(20) |  |  | PK | Codice del ruolo |
| `denominazione` | varchar(100) |  |  |  | Denominazione del ruolo |
| `descrizione` | text | sì |  |  | Descrizione di compiti e responsabilità |
| `riferimento_normativo` | varchar(200) | sì |  |  | Riferimento normativo del ruolo |
| `obbligatorio` | boolean |  | false |  | Vero se ogni soggetto NIS deve avere un incarico attivo per questo ruolo |
| `ordine` | smallint |  |  | UQ | Ordine di presentazione nel profilo |

**Vincoli**

- `uq_ruolo_ordine` (UNIQUE): `UNIQUE (ordine)`

### tipo_asset

Tipologie di asset, collegate alle sottocategorie ID.AM del Framework Nazionale

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(20) |  |  | PK | Codice della tipologia |
| `denominazione` | varchar(100) |  |  |  | Denominazione della tipologia |
| `descrizione` | text | sì |  |  | Descrizione ed esempi |
| `riferimento_fncs` | varchar(30) | sì |  |  | Sottocategoria del Framework Nazionale / requisito di riferimento (es. ID.AM-01) |

### livello_criticita

Scala a 4 livelli usata per riservatezza, integrità, disponibilità degli asset e per la criticità delle forniture

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `livello` | smallint |  |  | PK | Valore ordinale 1-4 |
| `codice` | varchar(10) |  |  | UQ | Codice: BASSA, MEDIA, ALTA, CRITICA |
| `denominazione` | varchar(50) |  |  |  | Etichetta leggibile |
| `descrizione` | text | sì |  |  | Criterio di attribuzione del livello |

**Vincoli**

- `uq_livello_criticita_codice` (UNIQUE): `UNIQUE (codice)`
- `ck_livello_criticita` (CHECK): `CHECK (livello BETWEEN 1 AND 4)`

### tipo_fornitura

Tipologie di fornitura (GV.SC-04: tipologia di fornitura nell'inventario dei fornitori)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `codice` | varchar(15) |  |  | PK | Codice della tipologia |
| `denominazione` | varchar(100) |  |  |  | Denominazione della tipologia |
| `descrizione` | text | sì |  |  | Descrizione ed esempi |

## Anagrafica del soggetto NIS

### organizzazione

Soggetti NIS (essenziali o importanti) censiti nel registro: ogni altra informazione è riferita a un'organizzazione

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `codice_fiscale` | varchar(16) |  |  | UQ | Codice fiscale del soggetto (chiave naturale, richiesto dalla piattaforma ACN) |
| `partita_iva` | varchar(11) | sì |  |  | Partita IVA |
| `denominazione` | varchar(200) |  |  |  | Denominazione o ragione sociale |
| `tipo_soggetto` | varchar(12) |  |  |  | Qualificazione NIS: ESSENZIALE o IMPORTANTE |
| `dimensione` | varchar(10) |  |  |  | Classe dimensionale (Raccomandazione 2003/361/CE) |
| `indirizzo_sede_legale` | varchar(200) |  |  |  | Indirizzo della sede legale (via e numero civico) |
| `cap` | varchar(5) |  |  |  | CAP della sede legale |
| `comune` | varchar(100) |  |  |  | Comune della sede legale |
| `provincia` | varchar(2) |  |  |  | Sigla della provincia della sede legale |
| `domicilio_digitale` | nis2.dm_email |  |  |  | Domicilio digitale (PEC) del soggetto |
| `email` | nis2.dm_email | sì |  |  | Indirizzo di posta elettronica ordinaria funzionale |
| `telefono` | varchar(30) | sì |  |  | Numero di telefono |
| `data_inclusione_elenco` | date | sì |  |  | Data di ricezione della comunicazione ACN di inserimento nell'elenco dei soggetti NIS |
| `stato` | varchar(10) |  | 'ATTIVA' |  | Stato del soggetto nel registro: ATTIVA o CESSATA |
| `versione` | integer |  | 1 |  | Numero di versione del record, incrementato dal trigger di versioning |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_organizzazione_cf` (UNIQUE): `UNIQUE (codice_fiscale)`
- `ck_organizzazione_cf` (CHECK): `CHECK (codice_fiscale ~ '^([0-9]{11}\|[A-Z0-9]{16})$')`
- `ck_organizzazione_piva` (CHECK): `CHECK (partita_iva ~ '^[0-9]{11}$')`
- `ck_organizzazione_tipo` (CHECK): `CHECK (tipo_soggetto IN ('ESSENZIALE', 'IMPORTANTE'))`
- `ck_organizzazione_dimensione` (CHECK): `CHECK (dimensione IN ('GRANDE', 'MEDIA', 'PICCOLA', 'MICRO'))`
- `ck_organizzazione_cap` (CHECK): `CHECK (cap ~ '^[0-9]{5}$')`
- `ck_organizzazione_provincia` (CHECK): `CHECK (provincia ~ '^[A-Z]{2}$')`
- `ck_organizzazione_telefono` (CHECK): `CHECK (telefono ~ '^\+?[0-9 ]{6,20}$')`
- `ck_organizzazione_stato` (CHECK): `CHECK (stato IN ('ATTIVA', 'CESSATA'))`
- `ck_organizzazione_versione` (CHECK): `CHECK (versione > 0)`

**Trigger**

- `trg_v_organizzazione` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### organizzazione_settore

Settori e sottosettori NIS in cui opera l'organizzazione (associazione N:M)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione | Organizzazione |
| `settore_codice` | varchar(10) |  |  | FK → sottosettore | Settore NIS |
| `sottosettore_codice` | varchar(10) | sì |  | FK → sottosettore | Sottosettore (facoltativo); la FK composta garantisce che appartenga al settore indicato |
| `principale` | boolean |  | false |  | Vero per il settore principale (al più uno per organizzazione) |

**Vincoli**

- `fk_orgset_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE CASCADE`
- `fk_orgset_settore` (FK): `FOREIGN KEY (settore_codice) REFERENCES nis2.settore (codice)`
- `fk_orgset_sottosettore` (FK): `FOREIGN KEY (settore_codice, sottosettore_codice) REFERENCES nis2.sottosettore (settore_codice, codice)`

**Indici secondari**

- `ux_orgset_settore` UNIQUE (organizzazione_id, settore_codice, coalesce(sottosettore_codice, ''))
- `ux_orgset_principale` UNIQUE (organizzazione_id) WHERE principale
- `ix_orgset_settore` (settore_codice, sottosettore_codice)

**Trigger**

- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

## Persone e responsabilità

### persona

Persone fisiche referenti (interne o di fornitori): dati personali ridotti al minimo necessario (art. 5 GDPR)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `nome` | varchar(100) |  |  |  | Nome |
| `cognome` | varchar(100) |  |  |  | Cognome |
| `codice_fiscale` | varchar(16) | sì |  | UQ | Codice fiscale: valorizzato solo quando richiesto (es. punto di contatto e sostituto) |
| `email` | nis2.dm_email |  |  |  | Posta elettronica, preferibilmente di servizio (univoca, senza distinzione maiuscole/minuscole) |
| `pec` | nis2.dm_email | sì |  |  | Posta elettronica certificata, se disponibile |
| `telefono` | varchar(30) | sì |  |  | Recapito telefonico di servizio |
| `qualifica` | varchar(150) | sì |  |  | Qualifica o funzione aziendale |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_persona_cf` (UNIQUE): `UNIQUE (codice_fiscale)`
- `ck_persona_cf` (CHECK): `CHECK (codice_fiscale ~ '^[A-Z]{6}[0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{3}[A-Z]$')`
- `ck_persona_telefono` (CHECK): `CHECK (telefono ~ '^\+?[0-9 ]{6,20}$')`
- `ck_persona_versione` (CHECK): `CHECK (versione > 0)`

**Indici secondari**

- `ux_persona_email` UNIQUE (lower(email))

**Trigger**

- `trg_v_persona` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### incarico

Responsabilità organizzative: associazione ternaria persona-organizzazione-ruolo con periodo di validità (storicizzata)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione | Organizzazione presso cui è conferito l'incarico |
| `persona_id` | bigint |  |  | FK → persona | Persona incaricata |
| `ruolo_codice` | varchar(20) |  |  | FK → ruolo | Ruolo ricoperto |
| `data_inizio` | date |  |  |  | Data di inizio validità (inclusa) |
| `data_fine` | date | sì |  |  | Data di fine validità (inclusa); NULL = incarico in corso |
| `atto_nomina` | varchar(200) | sì |  |  | Estremi dell'atto di nomina o della delega del rappresentante legale |
| `note` | text | sì |  |  | Note |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `fk_incarico_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE CASCADE`
- `fk_incarico_persona` (FK): `FOREIGN KEY (persona_id) REFERENCES nis2.persona (id) ON DELETE RESTRICT`
- `fk_incarico_ruolo` (FK): `FOREIGN KEY (ruolo_codice) REFERENCES nis2.ruolo (codice)`
- `ck_incarico_periodo` (CHECK): `CHECK (data_fine IS NULL OR data_fine >= data_inizio)`
- `ck_incarico_versione` (CHECK): `CHECK (versione > 0)`
- `ex_incarico_ruolo_unico` (EXCLUDE): `EXCLUDE USING gist ( organizzazione_id WITH =, ruolo_codice WITH =, (daterange(data_inizio, data_fine, '[]')) WITH && ) WHERE (ruolo_codice IN ('RAPPR_LEGALE', 'PDC', 'SPDC'))` — Rappresentante legale, punto di contatto e sostituto: un solo titolare per periodo
- `ex_incarico_pdc_distinti` (EXCLUDE): `EXCLUDE USING gist ( organizzazione_id WITH =, persona_id WITH =, (daterange(data_inizio, data_fine, '[]')) WITH && ) WHERE (ruolo_codice IN ('PDC', 'SPDC'))` — Il sostituto deve essere una persona diversa dal punto di contatto nello stesso periodo
- `ex_incarico_duplicato` (EXCLUDE): `EXCLUDE USING gist ( organizzazione_id WITH =, persona_id WITH =, ruolo_codice WITH =, (daterange(data_inizio, data_fine, '[]')) WITH && )`

**Indici secondari**

- `ix_incarico_org_ruolo_periodo` (organizzazione_id, ruolo_codice, data_inizio, data_fine)
- `ix_incarico_persona` (persona_id)

**Trigger**

- `trg_c_incarico_org_immutabile` BEFORE UPDATE OF organizzazione_id → `fn_trg_organizzazione_immutabile()`
- `trg_v_incarico` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

## Asset e servizi

### asset

Inventario degli asset (hardware, software, dati, reti, servizi di terzi, IP e domini) - misure ID.AM

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione, UQ | Organizzazione titolare dell'asset (non modificabile dopo l'inserimento) |
| `codice` | varchar(30) |  |  | UQ | Codice inventariale, univoco nell'organizzazione |
| `denominazione` | varchar(200) |  |  |  | Denominazione dell'asset |
| `descrizione` | text | sì |  |  | Descrizione e funzione svolta |
| `tipo_asset_codice` | varchar(20) |  |  | FK → tipo_asset | Tipologia di asset |
| `riservatezza` | smallint |  |  | FK → livello_criticita | Impatto della perdita di riservatezza (1-4) |
| `integrita` | smallint |  |  | FK → livello_criticita | Impatto della perdita di integrità (1-4) |
| `disponibilita` | smallint |  |  | FK → livello_criticita | Impatto della perdita di disponibilità (1-4) |
| `identificativo_tecnico` | varchar(255) | sì |  |  | Identificativo tecnico: hostname, numero di serie, blocco IP in notazione CIDR, nome di dominio |
| `ubicazione` | varchar(200) | sì |  |  | Sede, data center o regione cloud |
| `ambiente` | varchar(20) |  | 'PRODUZIONE' |  | Ambiente: PRODUZIONE, COLLAUDO, SVILUPPO, DISASTER_RECOVERY |
| `responsabile_id` | bigint | sì |  | FK → persona | Responsabile (owner) dell'asset; obbligatorio se criticità dichiarata >= 3 |
| `stato` | varchar(15) |  | 'ATTIVO' |  | Ciclo di vita: ATTIVO, IN_DISMISSIONE, DISMESSO |
| `data_attivazione` | date | sì |  |  | Data di messa in esercizio |
| `data_dismissione` | date | sì |  |  | Data di dismissione (obbligatoria se DISMESSO) |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_asset_codice` (UNIQUE): `UNIQUE (organizzazione_id, codice)`
- `fk_asset_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT`
- `fk_asset_tipo` (FK): `FOREIGN KEY (tipo_asset_codice) REFERENCES nis2.tipo_asset (codice)`
- `fk_asset_riservatezza` (FK): `FOREIGN KEY (riservatezza) REFERENCES nis2.livello_criticita (livello)`
- `fk_asset_integrita` (FK): `FOREIGN KEY (integrita) REFERENCES nis2.livello_criticita (livello)`
- `fk_asset_disponibilita` (FK): `FOREIGN KEY (disponibilita) REFERENCES nis2.livello_criticita (livello)`
- `fk_asset_responsabile` (FK): `FOREIGN KEY (responsabile_id) REFERENCES nis2.persona (id) ON DELETE RESTRICT`
- `ck_asset_ambiente` (CHECK): `CHECK (ambiente IN ('PRODUZIONE', 'COLLAUDO', 'SVILUPPO', 'DISASTER_RECOVERY'))`
- `ck_asset_stato` (CHECK): `CHECK (stato IN ('ATTIVO', 'IN_DISMISSIONE', 'DISMESSO'))`
- `ck_asset_date` (CHECK): `CHECK (data_dismissione IS NULL OR data_attivazione IS NULL OR data_dismissione >= data_attivazione)`
- `ck_asset_dismesso` (CHECK): `CHECK (stato <> 'DISMESSO' OR data_dismissione IS NOT NULL)`
- `ck_asset_responsabile_critico` (CHECK): `CHECK (GREATEST(riservatezza, integrita, disponibilita) < 3 OR responsabile_id IS NOT NULL)`
- `ck_asset_versione` (CHECK): `CHECK (versione > 0)`

**Indici secondari**

- `ix_asset_org_tipo` (organizzazione_id, tipo_asset_codice)
- `ix_asset_responsabile` (responsabile_id) WHERE responsabile_id IS NOT NULL
- `ix_asset_critici_dichiarati` (organizzazione_id, (GREATEST(riservatezza, integrita, disponibilita))) WHERE GREATEST(riservatezza, integrita, disponibilita) >= 3

**Trigger**

- `trg_c_asset_org_immutabile` BEFORE UPDATE OF organizzazione_id → `fn_trg_organizzazione_immutabile()`
- `trg_v_asset` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### servizio

Attività svolte e servizi erogati, con macro-area e categoria di rilevanza (elenco categorizzato, art. 30 D.Lgs. 138/2024)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione, UQ | Organizzazione che svolge l'attività o eroga il servizio (non modificabile) |
| `codice` | varchar(30) |  |  | UQ | Codice del servizio, univoco nell'organizzazione |
| `denominazione` | varchar(200) |  |  |  | Denominazione dell'attività o del servizio |
| `descrizione` | text |  |  |  | Descrizione dell'attività o del servizio (richiesta dal modello ACN) |
| `macro_area_codice` | varchar(10) |  |  | FK → macro_area | Macro-area del modello di categorizzazione |
| `categoria_codice` | varchar(10) |  |  | FK → categoria_rilevanza | Categoria di rilevanza attribuita |
| `motivazione_scostamento` | text | sì |  |  | Motivazione obbligatoria se la categoria differisce da quella pre-assegnata alla macro-area |
| `ambito` | varchar(8) |  |  |  | INTERNO (attività svolta internamente) o ESTERNO (servizio erogato a terzi) |
| `soggetto_perimetro` | boolean |  | false |  | Vero se soggetto al Perimetro di sicurezza nazionale cibernetica: impatto alto ed escluso dall'elenco |
| `responsabile_id` | bigint |  |  | FK → persona | Responsabile (owner) del servizio |
| `rto_ore` | integer | sì |  |  | Recovery Time Objective in ore (da Business Impact Analysis) |
| `rpo_ore` | integer | sì |  |  | Recovery Point Objective in ore (da Business Impact Analysis) |
| `stato` | varchar(10) |  | 'ATTIVO' |  | Stato: ATTIVO, SOSPESO, CESSATO |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_servizio_codice` (UNIQUE): `UNIQUE (organizzazione_id, codice)`
- `fk_servizio_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT`
- `fk_servizio_macro_area` (FK): `FOREIGN KEY (macro_area_codice) REFERENCES nis2.macro_area (codice)`
- `fk_servizio_categoria` (FK): `FOREIGN KEY (categoria_codice) REFERENCES nis2.categoria_rilevanza (codice)`
- `fk_servizio_responsabile` (FK): `FOREIGN KEY (responsabile_id) REFERENCES nis2.persona (id) ON DELETE RESTRICT`
- `ck_servizio_ambito` (CHECK): `CHECK (ambito IN ('INTERNO', 'ESTERNO'))`
- `ck_servizio_stato` (CHECK): `CHECK (stato IN ('ATTIVO', 'SOSPESO', 'CESSATO'))`
- `ck_servizio_perimetro` (CHECK): `CHECK (NOT soggetto_perimetro OR categoria_codice = 'ALTO')`
- `ck_servizio_rto` (CHECK): `CHECK (rto_ore IS NULL OR rto_ore >= 0)`
- `ck_servizio_rpo` (CHECK): `CHECK (rpo_ore IS NULL OR rpo_ore >= 0)`
- `ck_servizio_versione` (CHECK): `CHECK (versione > 0)`

**Indici secondari**

- `ix_servizio_org_macro_area` (organizzazione_id, macro_area_codice)
- `ix_servizio_responsabile` (responsabile_id)

**Trigger**

- `trg_c_servizio_categoria` BEFORE INSERT OR UPDATE OF macro_area_codice, categoria_codice, motivazione_scostamento, soggetto_perimetro → `fn_trg_servizio_categoria()`
- `trg_c_servizio_org_immutabile` BEFORE UPDATE OF organizzazione_id → `fn_trg_organizzazione_immutabile()`
- `trg_v_servizio` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### servizio_asset

Asset che supportano direttamente un servizio (associazione N:M)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `servizio_id` | bigint |  |  | FK → servizio, UQ | Servizio supportato |
| `asset_id` | bigint |  |  | FK → asset, UQ | Asset di supporto (stessa organizzazione del servizio) |
| `tipo_supporto` | varchar(10) |  | 'PRIMARIO' |  | PRIMARIO (indispensabile) o SECONDARIO |
| `note` | text | sì |  |  | Note |

**Vincoli**

- `uq_servizio_asset` (UNIQUE): `UNIQUE (servizio_id, asset_id)`
- `fk_servasset_servizio` (FK): `FOREIGN KEY (servizio_id) REFERENCES nis2.servizio (id) ON DELETE CASCADE`
- `fk_servasset_asset` (FK): `FOREIGN KEY (asset_id) REFERENCES nis2.asset (id) ON DELETE CASCADE`
- `ck_servasset_tipo` (CHECK): `CHECK (tipo_supporto IN ('PRIMARIO', 'SECONDARIO'))`

**Indici secondari**

- `ix_servasset_asset` (asset_id)

**Trigger**

- `trg_c_servizio_asset_coerenza` BEFORE INSERT OR UPDATE OF servizio_id, asset_id → `fn_trg_servizio_asset_coerenza()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### dipendenza_asset

Dipendenze tecniche tra asset (grafo orientato aciclico): asset_id dipende da asset_richiesto_id

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `asset_id` | bigint |  |  | FK → asset, UQ | Asset dipendente |
| `asset_richiesto_id` | bigint |  |  | FK → asset, UQ | Asset da cui dipende (stessa organizzazione) |
| `tipo_dipendenza` | varchar(15) |  |  | UQ | Natura della dipendenza: HOSTING, RETE, DATI, AUTENTICAZIONE, BACKUP, ALIMENTAZIONE, APPLICATIVA |
| `note` | text | sì |  |  | Note |

**Vincoli**

- `uq_dipendenza_asset` (UNIQUE): `UNIQUE (asset_id, asset_richiesto_id, tipo_dipendenza)`
- `fk_dipasset_asset` (FK): `FOREIGN KEY (asset_id) REFERENCES nis2.asset (id) ON DELETE CASCADE`
- `fk_dipasset_richiesto` (FK): `FOREIGN KEY (asset_richiesto_id) REFERENCES nis2.asset (id) ON DELETE CASCADE`
- `ck_dipasset_no_self` (CHECK): `CHECK (asset_id <> asset_richiesto_id)`
- `ck_dipasset_tipo` (CHECK): `CHECK (tipo_dipendenza IN ('HOSTING', 'RETE', 'DATI', 'AUTENTICAZIONE', 'BACKUP', 'ALIMENTAZIONE', 'APPLICATIVA'))`

**Indici secondari**

- `ix_dipasset_richiesto` (asset_richiesto_id)

**Trigger**

- `trg_c_dipendenza_asset_coerenza` BEFORE INSERT OR UPDATE OF asset_id, asset_richiesto_id → `fn_trg_dipendenza_asset_coerenza()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

## Terze parti

### fornitore

Anagrafica dei fornitori terzi, condivisa tra le organizzazioni del registro

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `denominazione` | varchar(200) |  |  |  | Ragione sociale |
| `identificativo_fiscale` | varchar(20) |  |  | UQ | Partita IVA o identificativo fiscale estero |
| `paese` | varchar(2) |  | 'IT' | UQ | Paese della sede (ISO 3166-1 alpha-2) |
| `sito_web` | varchar(200) | sì |  |  | Sito web istituzionale |
| `email` | nis2.dm_email | sì |  |  | Indirizzo generico del fornitore |
| `certificazione_iso27001` | boolean |  | false |  | Vero se il fornitore dichiara una certificazione ISO/IEC 27001 in corso di validità |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_fornitore_identificativo` (UNIQUE): `UNIQUE (paese, identificativo_fiscale)`
- `ck_fornitore_paese` (CHECK): `CHECK (paese ~ '^[A-Z]{2}$')`
- `ck_fornitore_versione` (CHECK): `CHECK (versione > 0)`

**Indici secondari**

- `ix_fornitore_denominazione` (lower(denominazione))

**Trigger**

- `trg_v_fornitore` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### contratto_fornitura

Forniture (contratti) tra un'organizzazione e un fornitore: inventario GV.SC-04 e servizi dei fornitori ID.AM-04

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione, UQ | Organizzazione committente (non modificabile) |
| `fornitore_id` | bigint |  |  | FK → fornitore | Fornitore |
| `codice` | varchar(30) |  |  | UQ | Codice o numero del contratto, univoco nell'organizzazione |
| `oggetto` | varchar(300) |  |  |  | Oggetto della fornitura |
| `tipo_fornitura_codice` | varchar(15) |  |  | FK → tipo_fornitura | Tipologia di fornitura |
| `criticita` | smallint |  |  | FK → livello_criticita | Criticità della fornitura per la sicurezza (1-4), usata per la prioritizzazione dei fornitori |
| `data_inizio` | date |  |  |  | Data di decorrenza |
| `data_fine` | date | sì |  |  | Data di scadenza; NULL = tempo indeterminato |
| `clausole_sicurezza` | boolean |  | false |  | Vero se il contratto contiene requisiti di sicurezza (GV.SC-05) |
| `localizzazione_dati` | varchar(2) | sì |  |  | Paese in cui sono trattati i dati (ISO 3166-1 alpha-2), rilevante per i trasferimenti extra SEE |
| `referente_fornitore_id` | bigint |  |  | FK → persona | Referente della fornitura presso il fornitore (estremi di contatto richiesti da GV.SC-04) |
| `referente_interno_id` | bigint | sì |  | FK → persona | Referente interno del contratto |
| `versione` | integer |  | 1 |  | Numero di versione del record |
| `creato_il` | timestamptz |  | now() |  | Istante di creazione del record |
| `modificato_il` | timestamptz |  | now() |  | Istante dell'ultima modifica |
| `modificato_da` | text |  | nis2.fn_utente_corrente() |  | Utente dell'ultima modifica |

**Vincoli**

- `uq_contratto_codice` (UNIQUE): `UNIQUE (organizzazione_id, codice)`
- `fk_contratto_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT`
- `fk_contratto_fornitore` (FK): `FOREIGN KEY (fornitore_id) REFERENCES nis2.fornitore (id) ON DELETE RESTRICT`
- `fk_contratto_tipo` (FK): `FOREIGN KEY (tipo_fornitura_codice) REFERENCES nis2.tipo_fornitura (codice)`
- `fk_contratto_criticita` (FK): `FOREIGN KEY (criticita) REFERENCES nis2.livello_criticita (livello)`
- `fk_contratto_ref_fornitore` (FK): `FOREIGN KEY (referente_fornitore_id) REFERENCES nis2.persona (id) ON DELETE RESTRICT`
- `fk_contratto_ref_interno` (FK): `FOREIGN KEY (referente_interno_id) REFERENCES nis2.persona (id) ON DELETE RESTRICT`
- `ck_contratto_periodo` (CHECK): `CHECK (data_fine IS NULL OR data_fine >= data_inizio)`
- `ck_contratto_localizzazione` (CHECK): `CHECK (localizzazione_dati ~ '^[A-Z]{2}$')`
- `ck_contratto_versione` (CHECK): `CHECK (versione > 0)`

**Indici secondari**

- `ix_contratto_fornitore` (fornitore_id)
- `ix_contratto_org_periodo` (organizzazione_id, data_inizio, data_fine)
- `ix_contratto_ref_fornitore` (referente_fornitore_id)
- `ix_contratto_ref_interno` (referente_interno_id) WHERE referente_interno_id IS NOT NULL

**Trigger**

- `trg_c_contratto_org_immutabile` BEFORE UPDATE OF organizzazione_id → `fn_trg_organizzazione_immutabile()`
- `trg_v_contratto_fornitura` BEFORE INSERT OR UPDATE → `fn_trg_versioning()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

### asset_fornitura

Dipendenza di un asset da una fornitura di terza parte (associazione N:M)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `asset_id` | bigint |  |  | FK → asset, UQ | Asset coinvolto |
| `contratto_id` | bigint |  |  | FK → contratto_fornitura, UQ | Contratto di fornitura (stessa organizzazione dell'asset) |
| `ruolo_fornitore` | varchar(15) |  |  | UQ | Ruolo del fornitore rispetto all'asset: EROGAZIONE, HOSTING, MANUTENZIONE, GESTIONE, SVILUPPO, LICENZA |
| `note` | text | sì |  |  | Note |

**Vincoli**

- `uq_asset_fornitura` (UNIQUE): `UNIQUE (asset_id, contratto_id, ruolo_fornitore)`
- `fk_assetforn_asset` (FK): `FOREIGN KEY (asset_id) REFERENCES nis2.asset (id) ON DELETE CASCADE`
- `fk_assetforn_contratto` (FK): `FOREIGN KEY (contratto_id) REFERENCES nis2.contratto_fornitura (id) ON DELETE CASCADE`
- `ck_assetforn_ruolo` (CHECK): `CHECK (ruolo_fornitore IN ('EROGAZIONE', 'HOSTING', 'MANUTENZIONE', 'GESTIONE', 'SVILUPPO', 'LICENZA'))`

**Indici secondari**

- `ix_assetforn_contratto` (contratto_id)

**Trigger**

- `trg_c_asset_fornitura_coerenza` BEFORE INSERT OR UPDATE OF asset_id, contratto_id → `fn_trg_asset_fornitura_coerenza()`
- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`

## Profili e storico

### profilo_acn

Snapshot versionati e immutabili dei profili generati (CSV) con impronta SHA-256, per accountability verso ACN

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo surrogato |
| `organizzazione_id` | bigint |  |  | FK → organizzazione, UQ | Organizzazione a cui si riferisce il profilo |
| `tipo_comunicazione` | varchar(25) |  |  | UQ | PROFILO_COMPLETO, AGGIORNAMENTO_ANNUALE (art. 7) o CATEGORIZZAZIONE (art. 30) |
| `anno_riferimento` | smallint |  |  | UQ | Anno della finestra di comunicazione |
| `numero_versione` | integer |  |  | UQ | Progressivo della versione per organizzazione, tipo e anno |
| `data_riferimento` | date |  |  |  | Data alla quale sono stati estratti i dati |
| `stato` | varchar(10) |  | 'BOZZA' |  | Workflow: BOZZA -> VALIDATO -> INVIATO |
| `contenuto_csv` | text |  |  |  | Documento CSV generato da fn_profilo_acn_csv |
| `impronta_sha256` | varchar(64) |  |  |  | Impronta SHA-256 del contenuto, per verificarne l'integrità |
| `numero_righe` | integer |  |  |  | Numero di righe dati (intestazione esclusa) |
| `note` | text | sì |  |  | Note |
| `generato_il` | timestamptz |  | now() |  | Istante di generazione |
| `generato_da` | text |  | nis2.fn_utente_corrente() |  | Utente che ha generato lo snapshot |
| `validato_il` | timestamptz | sì |  |  | Istante della validazione (controlli di qualità superati) |
| `inviato_il` | timestamptz | sì |  |  | Istante di registrazione dell'invio ad ACN |
| `protocollo_acn` | varchar(50) | sì |  |  | Estremi della ricevuta o del protocollo della piattaforma ACN |

**Vincoli**

- `uq_profilo_versione` (UNIQUE): `UNIQUE (organizzazione_id, tipo_comunicazione, anno_riferimento, numero_versione)`
- `fk_profilo_organizzazione` (FK): `FOREIGN KEY (organizzazione_id) REFERENCES nis2.organizzazione (id) ON DELETE RESTRICT`
- `ck_profilo_tipo` (CHECK): `CHECK (tipo_comunicazione IN ('PROFILO_COMPLETO', 'AGGIORNAMENTO_ANNUALE', 'CATEGORIZZAZIONE'))`
- `ck_profilo_stato` (CHECK): `CHECK (stato IN ('BOZZA', 'VALIDATO', 'INVIATO'))`
- `ck_profilo_anno` (CHECK): `CHECK (anno_riferimento BETWEEN 2024 AND 2100)`
- `ck_profilo_numero_versione` (CHECK): `CHECK (numero_versione > 0)`
- `ck_profilo_impronta` (CHECK): `CHECK (impronta_sha256 ~ '^[0-9a-f]{64}$')`
- `ck_profilo_validazione` (CHECK): `CHECK ((stato = 'BOZZA') = (validato_il IS NULL))`
- `ck_profilo_invio` (CHECK): `CHECK ((stato = 'INVIATO') = (inviato_il IS NOT NULL))`

**Indici secondari**

- `ix_profilo_in_lavorazione` (organizzazione_id, stato) WHERE stato <> 'INVIATO'

**Trigger**

- `trg_z_storico` AFTER INSERT OR UPDATE OR DELETE → `fn_trg_storico()`
- `trg_c_profilo_acn_immutabile` BEFORE UPDATE OR DELETE → `fn_trg_profilo_acn_immutabile()`

### storico_modifiche

Registro append-only di tutte le modifiche (audit trail e ricostruzione dello stato a una data)

| Colonna | Tipo | Null | Default | Chiavi | Descrizione |
|---|---|:-:|---|---|---|
| `id` | bigint |  | identity | PK | Identificativo progressivo |
| `tabella` | varchar(63) |  |  |  | Tabella modificata |
| `record_id` | bigint |  |  |  | Identificativo del record modificato |
| `organizzazione_id` | bigint | sì |  |  | Organizzazione interessata (senza FK: lo storico sopravvive alla cancellazione) |
| `operazione` | char(1) |  |  |  | I = inserimento, U = modifica, D = cancellazione |
| `versione` | integer | sì |  |  | Versione del record dopo l'operazione (prima, per le cancellazioni) |
| `dati_precedenti` | jsonb | sì |  |  | Immagine del record prima dell'operazione (JSONB) |
| `dati_nuovi` | jsonb | sì |  |  | Immagine del record dopo l'operazione (JSONB) |
| `campi_modificati` | text[] | sì |  |  | Elenco dei campi effettivamente variati (solo modifiche) |
| `utente` | text |  |  |  | Utente che ha eseguito l'operazione |
| `istante` | timestamptz |  | clock_timestamp() |  | Istante effettivo dell'operazione (clock_timestamp) |
| `id_transazione` | bigint |  | txid_current() |  | Identificativo della transazione, per raggruppare modifiche correlate |

**Vincoli**

- `ck_storico_operazione` (CHECK): `CHECK (operazione IN ('I', 'U', 'D'))`
- `ck_storico_dati` (CHECK): `CHECK ( (operazione = 'I' AND dati_precedenti IS NULL AND dati_nuovi IS NOT NULL) OR (operazione = 'U' AND dati_precedenti IS NOT NULL AND dati_nuovi IS NOT NULL) OR (operazione = 'D' AND dati_precedenti IS NOT NULL AND dati_nuovi IS NULL) )`

**Indici secondari**

- `ix_storico_record` (tabella, record_id, istante)
- `ix_storico_org_istante` (organizzazione_id, istante)
- `ix_storico_istante_brin` USING brin (istante)

**Trigger**

- `trg_storico_immutabile` BEFORE UPDATE OR DELETE → `fn_trg_storico_immutabile()`
- `trg_storico_no_truncate` BEFORE TRUNCATE → `fn_trg_storico_immutabile()`
