# 4. Istruzioni di deploy

## 4.1 Prerequisiti

| Componente | Versione | Note |
|---|---|---|
| PostgreSQL | ≥ 14 | Testato in CI su 14, 16 e 17 |
| Estensione `btree_gist` | inclusa nei moduli *contrib* | Necessaria per i vincoli di esclusione temporali; è già presente nelle immagini Docker ufficiali |
| Client `psql` | ≥ 12 | Gli script usano `\if`, `\ir`, `\gset` e il formato di output `csv` |
| Bash | qualsiasi versione recente | Solo per gli script in `scripts/` (su Windows: WSL o Git Bash) |
| Python | ≥ 3.9 | Solo per gli strumenti in `tools/`, non per l'uso del database |
| Graphviz | qualsiasi | Solo per rigenerare i diagrammi |

L'utente che installa deve poter creare oggetti nel database e ruoli nel cluster (`CREATEROLE`),
perché lo script `07_sicurezza.sql` crea i ruoli applicativi. In sviluppo si usa normalmente l'utente
`postgres`.

## 4.2 Avvio rapido con Docker

```bash
docker run -d --name nis2-pg -e POSTGRES_PASSWORD=nis2 -p 5432:5432 postgres:16

export PGHOST=localhost PGPORT=5432 PGUSER=postgres PGPASSWORD=nis2
createdb nis2

# schema + domini + dataset simulato + test
scripts/deploy.sh -d nis2 --ricrea --test
```

Al termine l'output riporta il riepilogo dei test per gruppo e la riga
`NOTICE: Tutti i N test superati`. Se un test fallisce, lo script termina con un codice di uscita
diverso da zero ed elenca i test falliti con il dettaglio dell'errore atteso e di quello ottenuto.

### Variante "solo Docker" (anche su Windows, senza installare psql)

Si monta la cartella del progetto dentro il container e si usa il `psql` che il container già contiene.
Da un terminale aperto nella cartella del progetto (PowerShell: sostituire `"$(pwd)"` con `"${PWD}"`):

```bash
docker run -d --name nis2-pg -e POSTGRES_PASSWORD=nis2 -v "$(pwd)":/progetto postgres:16
docker exec nis2-pg createdb -U postgres nis2
docker exec nis2-pg psql -U postgres -d nis2 -v dati_test=1 -f /progetto/sql/00_installa.sql
docker exec nis2-pg psql -U postgres -d nis2 -f /progetto/sql/test/esegui_test.sql
docker exec nis2-pg psql -U postgres -d nis2 -v cf=09900110018 -f /progetto/sql/query/01_asset_critici.sql
docker exec -it nis2-pg psql -U postgres -d nis2          # console interattiva (\q per uscire)
```

Se `createdb` risponde che il server non è pronto, attendere qualche secondo dopo `docker run` e riprovare.

## 4.3 Installazione passo per passo

Lo script `sql/00_installa.sql` esegue in **un'unica transazione** i file dello schema. In caso di
errore non resta nulla di installato a metà.

| Ordine | File | Contenuto |
|---|---|---|
| 1 | `01_schema.sql` | schema `nis2`, estensione, dominio `dm_email`, tabelle, vincoli, commenti (data dictionary) |
| 2 | `02_indici.sql` | indici secondari, ciascuno motivato |
| 3 | `03_trigger.sql` | funzioni di dominio, integrità fra tabelle, versioning, storico, immutabilità |
| 4 | `04_viste_funzioni.sql` | viste di profilo, controlli di qualità, funzioni CSV e ciclo di vita dei profili |
| 5 | `05_seed_domini.sql` | valori normativi (settori, macro-aree, categorie, ruoli, tipologie) |
| 6 | `07_sicurezza.sql` | ruoli applicativi e privilegi |
| 7 | `06_dati_test.sql` | solo con `-v dati_test=1`: dataset simulato, in una transazione separata |

```bash
psql -d nis2 -f sql/00_installa.sql                  # installazione di produzione (senza dati)
psql -d nis2 -v dati_test=1 -f sql/00_installa.sql   # con dataset simulato
psql -d nis2 -f sql/test/esegui_test.sql             # test (non modificano il database)
psql -d nis2 -f sql/99_disinstalla.sql               # rimozione completa dello schema
```

Lo script `scripts/deploy.sh` automatizza la sequenza, controlla la versione del server e accetta
le opzioni `--ricrea` (rimuove prima lo schema), `--dati-test` e `--test` (quest'ultima implica
il caricamento del dataset, necessario ai test).

## 4.4 Uso delle query e produzione dei CSV

Tutte le query di esempio accettano come parametri il codice fiscale dell'organizzazione e la data
di riferimento:

```bash
psql -d nis2 -v cf=09900110018 -v data_rif=2026-06-30 -f sql/query/01_asset_critici.sql
psql -d nis2 -v cf=09900110018 -f sql/query/02_servizi_erogati.sql
psql -d nis2 -v cf=09900110018 -f sql/query/03_dipendenze_terze_parti.sql
psql -d nis2 -v cf=09900110018 -f sql/query/04_punti_contatto.sql
psql -d nis2 -v cf=09900110018 -v fornitore='TeleRete Italia S.p.A.' -f sql/query/06_analisi_impatto_storico.sql

# esportazione dei documenti CSV in ./export
scripts/esporta_csv.sh nis2 09900110018 ./export 2026-06-30
```

Direttamente in SQL, da qualunque client:

```sql
SET nis2.data_riferimento = '2026-06-30';           -- facoltativo: default = oggi
SELECT nis2.fn_profilo_acn_csv(id)            FROM nis2.organizzazione WHERE codice_fiscale = '09900110018';
SELECT nis2.fn_elenco_categorizzato_csv(id)   FROM nis2.organizzazione WHERE codice_fiscale = '09900110018';
SELECT r.* FROM nis2.v_profilo_acn_righe r
  JOIN nis2.organizzazione o ON o.id = r.organizzazione_id
 WHERE o.codice_fiscale = '09900110018'
 ORDER BY r.ordine_sezione, r.progressivo;
```

## 4.5 Ruoli e utenti

Lo schema crea quattro ruoli di gruppo senza login. Gli utenti reali si creano come membri:

```sql
CREATE ROLE m_rossi   LOGIN PASSWORD '...' IN ROLE nis2_redazione;     -- aggiorna il registro
CREATE ROLE l_bianchi LOGIN PASSWORD '...' IN ROLE nis2_approvazione;  -- valida e registra l'invio
CREATE ROLE auditor   LOGIN PASSWORD '...' IN ROLE nis2_audit;         -- consulta lo storico
```

| Ruolo | Può | Non può |
|---|---|---|
| `nis2_lettura` | leggere registro, viste e CSV | leggere lo storico; modificare dati |
| `nis2_redazione` | quanto sopra + modificare il registro, generare bozze di profilo | validare o inviare profili; modificare le tabelle di dominio |
| `nis2_approvazione` | quanto sopra in lettura + validare i profili e registrarne l'invio | modificare il registro |
| `nis2_audit` | leggere lo storico e i profili | modificare qualsiasi dato |

La separazione fra chi redige e chi approva applica il principio dei "quattro occhi". Nessun ruolo
scrive direttamente su `profilo_acn` o `storico_modifiche`: le scritture avvengono solo tramite
funzioni `SECURITY DEFINER` e trigger, che applicano le regole. Per attribuire correttamente le
modifiche nello storico, un'applicazione che usa un'utenza tecnica condivisa deve impostare
l'utente reale a inizio transazione:

```sql
SELECT set_config('nis2.utente', 'mario.rossi@azienda.it', true);
```

## 4.6 Versioning dello schema e migrazioni

- La versione installata è registrata in `nis2.versione_schema` (numerazione semantica
  `maggiore.minore.patch`).
- Ogni modifica successiva è uno script in `sql/migrazioni/` con nome `V<versione>__<descrizione>.sql`,
  costruito sul modello `_modello_migrazione.sql`: verifica di non essere già stato applicato, gira
  in una transazione e registra la propria versione.
- Gli aggiornamenti dei valori normativi, per esempio un nuovo modello di categorizzazione ACN, sono
  migrazioni sui dati delle tabelle di dominio e non richiedono modifiche strutturali.
- Il repository Git conserva la storia di tutti gli script. È consigliato un tag per ogni versione
  dello schema (`git tag v1.0.0`).

## 4.7 Backup e conservazione

```bash
pg_dump -d nis2 -n nis2 -Fc -f nis2_$(date +%F).dump      # backup del solo schema nis2
pg_restore -d nis2_ripristino nis2_2026-06-30.dump        # ripristino (i ruoli vanno creati prima)
```

- I backup contengono dati personali e informazioni sulla sicurezza dell'organizzazione: vanno
  cifrati e conservati con accesso ristretto.
- Lo storico cresce in modo monotono. L'indice BRIN su `istante` mantiene efficienti le
  interrogazioni per periodo anche con molti milioni di righe. Un'eventuale politica di
  conservazione, per esempio l'archiviazione oltre i 10 anni, si realizza con un'utenza
  amministrativa che disabilita temporaneamente il trigger di immutabilità, e va documentata.

## 4.8 Integrazione continua

Il file `.github/workflows/test-database.yml` esegue a ogni push, su PostgreSQL 14, 16 e 17:

1. la verifica statica (`tools/verifica_sql.py`);
2. il controllo che dataset e valori attesi siano allineati al generatore;
3. l'installazione completa con dataset simulato e la suite di test;
4. l'esportazione dei CSV di esempio, scaricabili come artefatto della build.

## 4.9 Risoluzione dei problemi

| Sintomo | Causa probabile | Soluzione |
|---|---|---|
| `extension "btree_gist" is not available` | moduli contrib non installati | installare il pacchetto `postgresql-contrib` (o `postgresql-XX-contrib`) |
| `permission denied to create role` | utente senza `CREATEROLE` | eseguire l'installazione con un utente amministrativo |
| `unrecognized value "csv" for "format"` | client `psql` < 12 | aggiornare il client (il server può restare ≥ 14) |
| errore `NS001`...`NS009` durante l'uso | regola applicativa violata | vedi la tabella dei codici in `05_linee_guida.md`; il messaggio (e, dove presente, il suggerimento `HINT`) indica come correggere il dato |
| test falliti dopo modifiche al dataset | valori attesi non rigenerati | eseguire `python3 tools/genera_dati_test.py` |

## 4.10 Strumenti di sviluppo

| Comando | Effetto |
|---|---|
| `python3 tools/verifica_sql.py` | verifica statica: sintassi lessicale, riferimenti a oggetti e colonne, arità delle funzioni, completezza del data dictionary, codici di dominio |
| `python3 tools/genera_dati_test.py` | rigenera `06_dati_test.sql` e `test/01_valori_attesi.sql` validando i dati |
| `python3 tools/genera_documentazione.py` | rigenera data dictionary e schema logico dal DDL |
| `python3 tools/genera_er_concettuale.py` | rigenera il diagramma E-R concettuale |
