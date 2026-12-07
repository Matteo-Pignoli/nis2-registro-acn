# 3. Normalizzazione e trade-off progettuali

## 3.1 Obiettivo e metodo

La traccia richiede uno schema normalizzato almeno in terza forma normale (3NF). Per ogni tabella
si individuano le **dipendenze funzionali** (DF) significative e le **chiavi candidate**, quindi si
verifica la forma normale. Si punta alla forma normale di Boyce-Codd (BCNF), più restrittiva della 3NF:
una relazione è in BCNF se, per ogni DF non banale X → Y, X è una superchiave.

Richiamo delle forme normali usate:

- **1NF**: valori atomici, nessun gruppo ripetuto;
- **2NF**: nessun attributo non primo dipende da una parte di una chiave composta;
- **3NF**: nessun attributo non primo dipende transitivamente da una chiave;
- **BCNF**: ogni determinante è una superchiave.

Le chiavi surrogate (`id`) sono chiavi candidate per costruzione. Nelle tabelle del registro l'analisi
considera quindi anche le chiavi naturali, vincolate con `UNIQUE`: altrimenti una chiave surrogata
"nasconderebbe" ridondanze reali dietro un identificativo artificiale.

## 3.2 Analisi per tabella

| Tabella | Chiavi candidate | Dipendenze funzionali significative | Forma normale |
|---|---|---|---|
| `modello_categorizzazione`, `categoria_rilevanza`, `macro_area`, `ruolo`, `tipo_asset`, `livello_criticita`, `tipo_fornitura` | codice; per alcune anche livello, denominazione od ordine (UNIQUE) | codice → tutti gli attributi | BCNF |
| `settore` | codice; (allegato, numero) | codice → denominazione, allegato, numero, modello; (allegato, numero) → codice | BCNF (entrambi i determinanti sono chiavi) |
| `sottosettore` | codice | codice → settore, denominazione. L'`UNIQUE (settore_codice, codice)` è una superchiave, necessaria come destinazione della FK composta | BCNF |
| `categoria_predefinita` | (macro_area, modello) | (macro_area, modello) → categoria | BCNF |
| `organizzazione` | id; codice_fiscale | codice_fiscale → tutti gli attributi | 3NF/BCNF, vedi 3.3.1 |
| `organizzazione_settore` | id; (organizzazione, settore) | (organizzazione, settore) → principale, sottosettore | BCNF |
| `persona` | id; lower(email); codice_fiscale (se presente) | ciascuna chiave → tutti gli attributi | BCNF |
| `incarico` | id; (organizzazione, persona, ruolo, data_inizio) | chiave naturale → data_fine, atto, note | BCNF (vincoli temporali in 3.3.4) |
| `asset` | id; (organizzazione, codice) | (organizzazione, codice) → tutti gli attributi. `tipo_asset_codice → riferimento_fncs` è rappresentata in `tipo_asset`, non qui | BCNF |
| `servizio` | id; (organizzazione, codice) | (organizzazione, codice) → tutti gli attributi. La categoria **pre-assegnata** non è memorizzata (3.3.2) | BCNF |
| `servizio_asset`, `asset_fornitura`, `dipendenza_asset` | id; chiave naturale UNIQUE | chiave naturale → attributi dell'associazione | BCNF |
| `fornitore` | id; (paese, identificativo_fiscale) | chiave naturale → tutti gli attributi | BCNF |
| `contratto_fornitura` | id; (organizzazione, codice) | chiave naturale → tutti gli attributi | BCNF |
| `profilo_acn` | id; (organizzazione, tipo, anno, versione) | chiave naturale → tutti gli attributi; inoltre contenuto → impronta, numero_righe | 3NF non soddisfatta **per scelta**, vedi 3.3.5 |
| `storico_modifiche` | id | id → tutti gli attributi; `campi_modificati` derivabile dalle immagini JSON | 1NF in senso stretto non soddisfatta **per scelta**, vedi 3.3.6 |

Le 2NF non presentano criticità: tutte le tabelle con chiave naturale composta (`categoria_predefinita`,
tabelle associative) hanno attributi non primi che dipendono dall'intera chiave. Per esempio
`tipo_supporto` in `servizio_asset` descrive il legame tra quel servizio e quell'asset, non l'uno
o l'altro separatamente.

## 3.3 Casi particolari e trade-off

### 3.3.1 Comune e provincia della sede legale

In `organizzazione` sembrerebbe valere comune → provincia, che renderebbe la provincia
transitivamente dipendente dalla chiave. In realtà **non è una dipendenza funzionale**: in Italia
esistono comuni omonimi in province diverse (per esempio *Samone*, in provincia di Torino e di Trento),
quindi il solo nome del comune non determina la provincia. Anche CAP → comune non vale, perché un
CAP può servire più comuni e un comune più CAP.

La soluzione pienamente normalizzata sarebbe una tabella dei comuni con codice ISTAT. È stata
scartata: l'indirizzo è un dato anagrafico riportato così com'è nel profilo, non una dimensione
di analisi, e la tabella ISTAT andrebbe mantenuta a ogni variazione amministrativa. La scelta è
documentata come possibile evoluzione.

### 3.3.2 Categoria pre-assegnata: derivata, non memorizzata

La categoria pre-assegnata di un servizio dipende dalla macro-area e dal modello (Allegato 1 o 2),
che a sua volta dipende dal settore principale dell'organizzazione. Memorizzarla in `servizio`
creerebbe una dipendenza transitiva: macro-area + modello → categoria pre-assegnata. Se
l'organizzazione cambiasse settore principale, i valori memorizzati diventerebbero incoerenti.

È quindi calcolata da `fn_categoria_predefinita()` a partire da `categoria_predefinita`.
In `servizio` è memorizzata solo la categoria **attribuita**, che è una scelta del soggetto e non
un dato derivabile. La coerenza fra le due, cioè l'obbligo di motivare lo scostamento, è garantita
da un trigger. Un CHECK non basterebbe, perché il confronto coinvolge altre tabelle.

### 3.3.3 Criticità effettiva: calcolata in vista, non materializzata

La criticità effettiva di un asset dipende dalla terna R/I/D, dai servizi supportati e dall'intero
grafo delle dipendenze. Memorizzarla richiederebbe di ricalcolarla a ogni modifica di asset,
servizi, collegamenti o dipendenze, anche per asset "lontani" nel grafo. Si è scelto di calcolarla
nella vista `v_asset_criticita` con una CTE ricorsiva.

| Opzione | Vantaggi | Svantaggi |
|---|---|---|
| Vista ricorsiva (scelta) | Sempre coerente, nessun codice di sincronizzazione | Costo di calcolo a ogni interrogazione |
| Colonna aggiornata da trigger | Lettura immediata | Trigger complessi e costosi a cascata, rischio di incoerenza |
| Vista materializzata | Lettura immediata, codice semplice | Dati non aggiornati fra un `REFRESH` e l'altro |

Per un singolo soggetto il grafo contiene tipicamente da centinaia a poche migliaia di nodi. Con
gli indici su `dipendenza_asset` la visita è rapida e la vista resta la scelta più semplice e sicura.
Se servisse, la vista materializzata si otterrebbe senza modificare le interrogazioni.

### 3.3.4 Vincoli temporali sugli incarichi

La BCNF non basta a esprimere regole come "un solo punto di contatto per volta": due righe con
periodi sovrapposti non violano alcuna dipendenza funzionale, ma violano la regola. Sono state
usate le estensioni temporali di PostgreSQL: vincoli di esclusione `EXCLUDE USING gist` su intervalli
`daterange`, con l'estensione `btree_gist`. L'alternativa, un trigger che controlla le
sovrapposizioni, sarebbe esposta a condizioni di concorrenza: due transazioni parallele potrebbero
inserire due punti di contatto senza vedersi. Il vincolo di esclusione è invece verificato
dall'indice in modo atomico.

### 3.3.5 Snapshot dei profili: ridondanza intenzionale

`profilo_acn` duplica in forma di testo CSV dati già presenti nelle tabelle, e l'impronta SHA-256
e il numero di righe sono funzione del contenuto. È una denormalizzazione deliberata, per due motivi.

1. **Valore probatorio**: ciò che è stato comunicato ad ACN deve restare identico nel tempo, anche
   quando i dati del registro cambiano. Ricostruirlo dallo storico sarebbe possibile ma fragile.
2. **Integrità**: l'impronta memorizzata permette di verificare che il documento non sia stato
   alterato (`fn_verifica_integrita_profilo`). Se fosse ricalcolata al volo non proverebbe nulla.

Il rischio tipico della ridondanza, l'incoerenza, è neutralizzato dal fatto che lo snapshot è
immutabile: un trigger impedisce di modificare contenuto e impronta, e di alterare un profilo inviato.

### 3.3.6 Storico delle modifiche in JSONB

`storico_modifiche` memorizza l'immagine del record prima e dopo la modifica in due colonne `jsonb`,
più l'elenco dei campi modificati (`text[]`), ricavabile dalle due immagini. A rigore non è in 1NF,
perché i valori non sono atomici, e contiene un dato derivato. Le alternative considerate:

| Opzione | Vantaggi | Svantaggi |
|---|---|---|
| Tabella generica con JSONB (scelta) | Un solo trigger per tutte le tabelle; regge l'evoluzione dello schema (una colonna aggiunta non richiede modifiche); interrogabile con gli operatori JSON | Dati meno tipizzati; interrogazioni sui valori storici meno immediate |
| Una tabella di storico per ogni tabella | Tipizzazione completa | Tabelle duplicate da mantenere allineate a ogni modifica dello schema |
| Tabelle temporali di sistema (SQL:2011) | Standard | Non supportate nativamente da PostgreSQL |

Lo storico è un registro di audit, non una base per elaborazioni. La scelta privilegia completezza
e manutenibilità. `campi_modificati` è ridondante ma rende immediata la domanda più frequente
("chi ha cambiato il punto di contatto?") senza confrontare documenti JSON.

### 3.3.7 Tabelle di dominio, CHECK o tipi ENUM

Per i valori ammessi di una colonna si è scelto caso per caso.

- **Tabelle di dominio** per i valori *normativi* (settori, macro-aree, categorie, ruoli, tipologie).
  Hanno descrizioni e attributi propri, per esempio il modello del settore o il flag `obbligatorio`
  del ruolo. Possono cambiare con un nuovo provvedimento ACN e vanno aggiornate con una migrazione
  sui dati, senza modificare lo schema.
- **CHECK ... IN (...)** per insiemi *tecnici* piccoli e stabili, legati alla logica
  dell'applicazione: stato del profilo, ambito del servizio, tipo di dipendenza.
- **Tipi ENUM** scartati: aggiungere o rinominare valori è scomodo, rimuoverli non è possibile senza
  ricreare il tipo, e non si possono associare descrizioni.

### 3.3.8 Chiavi surrogate e chiavi naturali

Le tabelle del registro usano chiavi surrogate `bigint GENERATED ALWAYS AS IDENTITY`, per tre motivi:
le chiavi naturali possono cambiare (un codice asset rinominato, una ragione sociale), sarebbero
composte (organizzazione + codice) e appesantirebbero le FK e le tabelle associative. Le chiavi
naturali restano comunque vincolate con `UNIQUE`, quindi non si perde integrità.
Le tabelle di dominio usano invece il codice come chiave primaria: è stabile per definizione e rende
leggibili i dati senza join (es. `ruolo_codice = 'PDC'`).

### 3.3.9 Coerenza fra organizzazioni: trigger o FK composte

Le tabelle associative (`servizio_asset`, `dipendenza_asset`, `asset_fornitura`) non devono collegare
oggetti di organizzazioni diverse. Un'alternativa dichiarativa sarebbe replicare `organizzazione_id`
nelle tabelle associative e usare FK composte `(organizzazione_id, id)`. Si è preferito un trigger
(errore NS001): la soluzione dichiarativa introduce una colonna ridondante in ogni tabella associativa
e rende più verbose tutte le FK, a fronte di un controllo semplice da esprimere in procedura.
Il trigger `trg_c_*_org_immutabile` impedisce inoltre di spostare un asset, un servizio o un contratto
in un'altra organizzazione, che aggirerebbe il controllo.

### 3.3.10 CHECK su colonne opzionali

Alcuni vincoli riguardano colonne che ammettono NULL: `ck_organizzazione_piva`, `ck_persona_cf`,
`ck_contratto_localizzazione`. In SQL un CHECK il cui risultato è sconosciuto (NULL) è considerato
soddisfatto. Il comportamento è voluto: il dato è facoltativo, ma se presente deve essere
formalmente corretto. Lo stesso vale per `UNIQUE (codice_fiscale)` in `persona`, che ammette più
persone senza codice fiscale.

### 3.3.11 Cancellazione logica o fisica

Gli oggetti che hanno una "vita" nel registro (asset, servizi, contratti, incarichi) non si
cancellano: si chiudono con uno stato e una data (dismissione, cessazione, fine incarico), così da
poter produrre profili a date passate. La cancellazione fisica resta possibile, per esempio per
correggere un inserimento errato. In quel caso lo storico conserva comunque l'immagine del record
eliminato. Le FK verso le persone sono `ON DELETE RESTRICT`: non si può eliminare chi risulta
referente o responsabile.

## 3.4 Sintesi

Tutte le tabelle del registro e di dominio sono in **BCNF**. Le deroghe riguardano solo le due
tabelle di supporto all'accountability, `profilo_acn` e `storico_modifiche`, e sono deliberate:
servono a conservare prove immutabili e un audit trail completo, e il rischio di incoerenza è
annullato dal fatto che entrambe sono in sola aggiunta o immutabili. I dati derivati "vivi"
(categoria pre-assegnata, criticità effettiva) non sono memorizzati ma calcolati.
