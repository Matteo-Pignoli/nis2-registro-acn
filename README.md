# Registro NIS2 / ACN

Base dati relazionale per catalogare **asset, servizi, dipendenze e responsabilità** di un'organizzazione
e produrre le informazioni richieste dall'Agenzia per la Cybersicurezza Nazionale (ACN) nell'ambito
della direttiva NIS2 (D.Lgs. 138/2024).

*Project work - Corso di Laurea in Informatica per le Aziende Digitali (L-31) -
Tema 2 "Privacy e sicurezza aziendale", traccia PW 19.*

![Schema E-R concettuale](docs/img/er_concettuale.png)

## Caratteristiche principali

- **Schema normalizzato (BCNF)** su PostgreSQL: 24 tabelle, 201 colonne documentate con `COMMENT ON`,
  34 chiavi esterne, vincoli CHECK, UNIQUE e di esclusione temporale.
- **Modello di categorizzazione ACN 2026**: 10 macro-aree, 4 categorie di rilevanza, modelli
  Allegato 1 e 2 determinati automaticamente dal settore; obbligo di motivare gli scostamenti dalla
  categoria pre-assegnata; esclusione dei servizi del Perimetro.
- **Criticità ereditata lungo il grafo delle dipendenze**: un asset da cui dipende un sistema critico
  diventa critico anche se dichiarato "medio" (CTE ricorsiva, grafo garantito aciclico da trigger).
- **Versioning e storico**: versione per record con controllo ottimistico della concorrenza,
  storico append-only con immagine prima/dopo in JSONB, ricostruzione dello stato a una data.
- **Profili "alla data"**: tutte le viste accettano una data di riferimento (incarichi, asset in
  esercizio, contratti in vigore), così si ottiene il profilo di oggi o dell'anno scorso.
- **Output CSV** conforme a RFC 4180 e protetto dalla *CSV injection*; **snapshot immutabili** dei
  profili con impronta SHA-256 e ciclo BOZZA → VALIDATO → INVIATO.
- **Sicurezza**: ruoli con privilegi minimi e separazione fra chi redige e chi approva; minimizzazione
  dei dati personali.
- **Qualità**: 142 asserzioni automatiche; valori attesi calcolati con un'implementazione Python
  indipendente; verificatore statico; integrazione continua su PostgreSQL 14, 16 e 17.

## Dove trovare i deliverable richiesti

| Richiesta della traccia | Dove si trova |
|---|---|
| CREATE TABLE con PK/FK, indici, vincoli di integrità | [`sql/01_schema.sql`](sql/01_schema.sql), [`sql/02_indici.sql`](sql/02_indici.sql) |
| Trigger o stored procedure per versioning e storico | [`sql/03_trigger.sql`](sql/03_trigger.sql) |
| Script di popolamento con dati di test | [`sql/05_seed_domini.sql`](sql/05_seed_domini.sql), [`sql/06_dati_test.sql`](sql/06_dati_test.sql) |
| Query per azienda: asset critici, servizi, terze parti, punti di contatto | [`sql/query/01`](sql/query/01_asset_critici.sql) … [`04`](sql/query/04_punti_contatto.sql) |
| View o funzione SQL che produce il documento CSV | [`sql/04_viste_funzioni.sql`](sql/04_viste_funzioni.sql): `v_profilo_acn_righe`, `fn_profilo_acn_csv`, `fn_elenco_categorizzato_csv`; esportazione: [`sql/query/05_esporta_csv.sql`](sql/query/05_esporta_csv.sql) |
| ER diagram (immagine) | [`docs/img/er_concettuale.png`](docs/img/er_concettuale.png), [`docs/img/er_logico.png`](docs/img/er_logico.png) (anche in SVG) |
| Data dictionary | [`docs/02_data_dictionary.md`](docs/02_data_dictionary.md) |
| Scelte di normalizzazione e trade-off | [`docs/03_normalizzazione.md`](docs/03_normalizzazione.md) |
| Istruzioni di deploy | [`docs/04_deploy.md`](docs/04_deploy.md) |
| Linee guida | [`docs/05_linee_guida.md`](docs/05_linee_guida.md) |
| Script di test e dataset simulato | [`sql/test/`](sql/test/), [`tools/genera_dati_test.py`](tools/genera_dati_test.py) |

## Avvio rapido

Requisiti: PostgreSQL ≥ 14 con i moduli contrib (`btree_gist`), client `psql` ≥ 12.

```bash
docker run -d --name nis2-pg -e POSTGRES_PASSWORD=nis2 -p 5432:5432 postgres:16
export PGHOST=localhost PGUSER=postgres PGPASSWORD=nis2
createdb nis2

scripts/deploy.sh -d nis2 --ricrea --test          # schema + dataset simulato + test
scripts/esporta_csv.sh nis2 09900110018 ./export   # CSV del profilo dell'azienda di esempio
```

Oppure solo con `psql`:

```bash
psql -d nis2 -v dati_test=1 -f sql/00_installa.sql
psql -d nis2 -f sql/test/esegui_test.sql
psql -d nis2 -v cf=09900110018 -f sql/query/01_asset_critici.sql
```

Dettagli, ruoli, migrazioni e backup in [`docs/04_deploy.md`](docs/04_deploy.md).

## Struttura del repository

```
├── sql/
│   ├── 00_installa.sql            installazione transazionale (-v dati_test=1 per il dataset)
│   ├── 01_schema.sql              tabelle, vincoli, commenti (data dictionary nel catalogo)
│   ├── 02_indici.sql              indici secondari motivati
│   ├── 03_trigger.sql             integrità fra tabelle, aciclicità, versioning, storico
│   ├── 04_viste_funzioni.sql      viste di profilo, controlli di qualità, CSV, ciclo dei profili
│   ├── 05_seed_domini.sql         valori normativi (settori, macro-aree, categorie, ruoli...)
│   ├── 06_dati_test.sql           dataset simulato (generato)
│   ├── 07_sicurezza.sql           ruoli e privilegi
│   ├── 99_disinstalla.sql
│   ├── migrazioni/                modello per le migrazioni versionate
│   ├── query/                     query per azienda, esportazione CSV, analisi d'impatto e storico
│   └── test/                      suite di test (eseguita in transazione con ROLLBACK)
├── docs/
│   ├── 01_modello_concettuale.md  requisiti, schema E-R, scelte di modellazione, traduzione logica
│   ├── 02_data_dictionary.md      generato dal DDL
│   ├── 03_normalizzazione.md      dipendenze funzionali, forme normali, trade-off
│   ├── 04_deploy.md
│   ├── 05_linee_guida.md          popolamento, ciclo annuale ACN, controlli, errori, sicurezza
│   └── img/                       diagrammi E-R concettuale e logico (PNG, SVG, sorgenti)
├── scripts/                       deploy.sh, esegui_test.sh, esporta_csv.sh
├── tools/                         generatori (dataset, documentazione, diagrammi) e verificatore
└── .github/workflows/             integrazione continua
```

## Il dataset simulato

Tre organizzazioni fittizie, scelte per coprire casi diversi:

| Organizzazione | Settore | Modello | Casi dimostrati |
|---|---|---|---|
| Acquedotto Sabino Servizi Idrici S.p.A. | Acqua potabile (+ acque reflue) | Allegato 1 | avvicendamento del punto di contatto, profilo 2025 già inviato, servizio del Perimetro, asset dismesso, fornitore extra UE, criticità ereditata |
| CloudNova Data Center S.p.A. | Infrastrutture digitali | Allegato 2 | Logistica con categoria diversa fra i due allegati, sostituto senza codice fiscale |
| Meccanica Tirrena S.r.l. | Fabbricazione di macchinari | Allegato 1 | referente CSIRT mancante: profilo non validabile; fornitore che è anche soggetto NIS |

Tutti gli identificativi sono fittizi: partite IVA e codici fiscali hanno il carattere di controllo
volutamente errato, i domini usano il TLD riservato `.example`, gli indirizzi IP appartengono ai
blocchi di documentazione (RFC 5737).

## Test

`sql/test/esegui_test.sql` esegue 142 asserzioni in una transazione annullata al termine:

| Gruppo | Contenuto |
|---|---|
| vincoli | 37 casi: ogni regola di integrità è provata con un'operazione vietata e lo SQLSTATE atteso, più alcune operazioni lecite |
| viste | 48 confronti con i valori attesi calcolati in Python a due date di riferimento, più casi notevoli |
| csv | formato RFC 4180, neutralizzazione delle formule, intestazioni, sezioni per tipo di comunicazione |
| versioning | incremento di versione, modifiche nulle, metadati non falsificabili, concorrenza, storico, stato a una data |
| profili | ciclo BOZZA → VALIDATO → INVIATO, immutabilità, integrità, allineamento ai dati, controlli bloccanti |

## Avvertenze

- I riferimenti normativi (D.Lgs. 138/2024, Determinazione ACN 155238/2026) sono aggiornati alla
  data di redazione e vanno ricontrollati sui testi ufficiali: i valori sono isolati nelle tabelle
  di dominio per poterli aggiornare con una migrazione.
- I CSV sono documenti di supporto alla compilazione e all'accountability, non un formato di
  importazione ufficiale della piattaforma ACN.
