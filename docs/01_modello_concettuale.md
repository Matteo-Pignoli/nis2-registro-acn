# 1. Analisi dei requisiti e modello concettuale

## 1.1 Contesto

Il D.Lgs. 138/2024, che recepisce la direttiva (UE) 2022/2555 (NIS2), impone ai soggetti
essenziali e importanti una serie di comunicazioni all'Agenzia per la Cybersicurezza Nazionale
(ACN) tramite la piattaforma digitale NIS. Oltre alla registrazione e all'aggiornamento annuale
dei dati identificativi (punti di contatto, spazi di indirizzamento IP pubblici, nomi di dominio),
l'art. 30 prevede la comunicazione dell'**elenco delle attività e dei servizi** con la relativa
**categorizzazione**. Le modalità sono state definite dalla Determinazione ACN n. 155238 del
20 aprile 2026, che:

- fissa la finestra di comunicazione **dal 1° maggio al 30 giugno** di ogni anno, a partire dal 2026;
- adotta un modello di categorizzazione con **10 macro-aree** e **4 categorie di rilevanza**
  (impatto minimo, basso, medio, alto);
- prevede due allegati (modello "Allegato 1" e "Allegato 2") che si applicano a soggetti di settori
  diversi e differiscono solo per la macro-area *Logistica* (impatto basso nell'Allegato 1, minimo
  nell'Allegato 2);
- consente di attribuire una categoria diversa da quella pre-assegnata, purché la scelta sia
  motivata da una valutazione d'impatto documentata;
- esclude dall'elenco i servizi già censiti nel Perimetro di sicurezza nazionale cibernetica
  (D.L. 105/2019), considerati di impatto alto.

Il progetto realizza una base dati che raccoglie in modo strutturato, storicizzato e verificabile
le informazioni necessarie a queste comunicazioni e produce le porzioni di profilo in formato CSV.

> **Nota.** I riferimenti normativi sono stati verificati alla data di redazione. Prima della consegna
> e di ogni uso reale è opportuno riscontrarli sui testi ufficiali pubblicati da ACN, perché le
> determinazioni attuative sono soggette ad aggiornamento. I valori normativi sono isolati nelle
> tabelle di dominio (`sql/05_seed_domini.sql`) proprio per poterli aggiornare senza toccare lo schema.

Fonti consultate:
[Determinazione ACN 155238/2026](https://www.acn.gov.it/portale/documents/d/guest/detacn_categorizzazione_260409-v8_signed);
[sintesi del modello di categorizzazione](https://www.aegister.com/it/cms/insights/nis-categorizzazione-attivita-servizi-acn-2026/).

## 1.2 Dai requisiti informativi al modello

La tabella collega ogni requisito informativo all'elemento del modello che lo soddisfa e
all'oggetto SQL che produce il relativo output.

| Requisito informativo | Elementi del modello | Output (vista / funzione) |
|---|---|---|
| Dati identificativi del soggetto, tipologia (essenziale/importante), settori e sottosettori | ORGANIZZAZIONE, OPERA_IN, SETTORE, SOTTOSETTORE | sezione `ANAGRAFICA` di `v_profilo_acn_righe` |
| Punti di contatto (rappresentante legale, punto di contatto e sostituto, referente CSIRT) con storia delle designazioni | PERSONA, RUOLO, INCARICO (con periodo di validità) | `v_punti_contatto` |
| Spazi di indirizzamento IP pubblici e nomi di dominio | ASSET di tipo `IP_PUBBLICO` e `DOMINIO` | `v_risorse_internet` |
| Elenco categorizzato di attività e servizi (art. 30) | SERVIZIO, MACRO_AREA, CATEGORIA_RILEVANZA, PREASSEGNA, MODELLO_CATEGORIZZAZIONE | `v_servizi_erogati`, `fn_elenco_categorizzato_csv` |
| Motivazione degli scostamenti dalla categoria pre-assegnata | attributo di SERVIZIO + regola (trigger) | controllo QC03 |
| Asset critici a supporto dei servizi (inventario, ID.AM del Framework nazionale) | ASSET, SUPPORTA, DIPENDE_DA | `v_asset_criticita`, `v_asset_critici` |
| Dipendenze da terze parti (catena di approvvigionamento, GV.SC) | FORNITORE, CONTRATTO_FORNITURA, COPRE, referenti | `v_dipendenze_terze_parti` |
| Accountability: cosa è stato comunicato, quando e da chi | PROFILO_ACN (snapshot immutabile con impronta) + storico | `fn_genera_profilo`, `fn_valida_profilo`, `fn_registra_invio` |
| Ricostruzione dei dati a una data passata | storico delle modifiche, periodi di validità | `fn_stato_alla_data`, parametro `nis2.data_riferimento` |

## 1.3 Glossario

| Termine | Significato nel progetto |
|---|---|
| Organizzazione | Soggetto NIS (essenziale o importante) per cui si compila il profilo |
| Asset | Qualsiasi risorsa da proteggere: hardware, sistemi OT, software, reti, servizi cloud, dati, infrastrutture fisiche, blocchi IP pubblici, nomi di dominio |
| Servizio | Attività o servizio del soggetto, da collocare in una macro-area e categorizzare |
| Macro-area | Una delle 10 aree del modello ACN (es. *Monitoraggio e controllo*) |
| Categoria di rilevanza | Impatto della compromissione: minimo, basso, medio, alto |
| Modello di categorizzazione | Allegato 1 o 2 della Determinazione: stabilisce la categoria pre-assegnata di ogni macro-area |
| Criticità (asset) | Livello 1-4 (bassa, media, alta, critica). Si distingue fra dichiarata (terna riservatezza/integrità/disponibilità), derivata dai servizi ed ereditata dalle dipendenze |
| Incarico | Attribuzione di un ruolo a una persona presso un'organizzazione, in un periodo |
| Profilo | Documento CSV generato per un'organizzazione a una data di riferimento, conservato come snapshot |
| Data di riferimento | Data "alla quale" sono valutati incarichi, asset in esercizio e contratti in vigore |

## 1.4 Schema concettuale

![Schema Entità-Relazione concettuale](img/er_concettuale.png)

Il diagramma usa la notazione con cardinalità **(min,max)**: il valore su ciascun ramo indica a
quante istanze dell'associazione partecipa ogni istanza dell'entità. Gli identificatori sono
sottolineati; l'attributo preceduto da "/" è derivato.

### Entità

| Entità | Descrizione | Identificatore |
|---|---|---|
| ORGANIZZAZIONE | Soggetto NIS | codice fiscale |
| SETTORE, SOTTOSETTORE | Settori e sottosettori degli allegati I-IV del D.Lgs. 138/2024 | codice |
| MODELLO_CATEGORIZZAZIONE | Allegato 1 o 2 della Determinazione | codice |
| MACRO_AREA | Le 10 macro-aree del modello ACN | codice |
| CATEGORIA_RILEVANZA | Le 4 categorie di rilevanza | codice |
| PERSONA | Persone fisiche: personale interno e referenti dei fornitori | id (il codice fiscale è opzionale per minimizzazione) |
| RUOLO | Ruoli organizzativi rilevanti ai fini NIS | codice |
| ASSET | Risorse da proteggere, con terna R/I/D | organizzazione + codice (identificatore esterno) |
| SERVIZIO | Attività e servizi da categorizzare | organizzazione + codice (identificatore esterno) |
| FORNITORE | Terze parti, anche estere; condivise fra organizzazioni | paese + identificativo fiscale |
| CONTRATTO_FORNITURA | Rapporto di fornitura di un'organizzazione | organizzazione + codice (identificatore esterno) |
| PROFILO_ACN | Snapshot di un profilo generato | organizzazione + tipo + anno + versione |

### Associazioni

| Associazione | Entità e cardinalità | Significato |
|---|---|---|
| OPERA_IN | ORGANIZZAZIONE (1,N) – SETTORE (0,N) | Settori in cui opera il soggetto; attributi *principale* e *sottosettore* |
| ARTICOLATO_IN | SETTORE (0,N) – SOTTOSETTORE (1,1) | Gerarchia settore/sottosettore |
| ADOTTA | SETTORE (1,1) – MODELLO (0,N) | Modello di categorizzazione previsto per il settore |
| PREASSEGNA | MACRO_AREA (1,N) – MODELLO (1,N) – CATEGORIA (0,N) | Ternaria: categoria pre-assegnata a ogni macro-area in ciascun modello |
| INCARICO | ORGANIZZAZIONE (1,N) – PERSONA (0,N) – RUOLO (0,N) | Ternaria storicizzata: attributi data inizio, data fine, atto di nomina |
| POSSIEDE | ORGANIZZAZIONE (0,N) – ASSET (1,1) | Inventario degli asset |
| EROGA | ORGANIZZAZIONE (0,N) – SERVIZIO (1,1) | Attività e servizi del soggetto |
| SUPPORTA | SERVIZIO (0,N) – ASSET (0,N) | Asset necessari al servizio; attributo *tipo di supporto* (primario/secondario) |
| DIPENDE_DA | ASSET (0,N) dipendente – ASSET (0,N) richiesto | Ricorsiva: grafo delle dipendenze tecniche; attributo *tipo di dipendenza* |
| COLLOCATO_IN | SERVIZIO (1,1) – MACRO_AREA (0,N) | Macro-area del servizio |
| CATEGORIZZATO | SERVIZIO (1,1) – CATEGORIA (0,N) | Categoria attribuita dal soggetto |
| RESPONSABILE ASSET / SERVIZIO | PERSONA (0,N) – ASSET (0,1) / SERVIZIO (1,1) | Responsabilità operative |
| STIPULA | ORGANIZZAZIONE (0,N) – CONTRATTO (1,1) | Contratti di fornitura del soggetto |
| FORNISCE | FORNITORE (0,N) – CONTRATTO (1,1) | Controparte del contratto |
| COPRE | CONTRATTO (0,N) – ASSET (0,N) | Asset forniti, ospitati, gestiti o manutenuti; attributo *ruolo del fornitore* |
| REFERENTE FORNITORE / INTERNO | PERSONA (0,N) – CONTRATTO (1,1) / (0,1) | Punti di contatto del rapporto di fornitura |
| GENERA | ORGANIZZAZIONE (0,N) – PROFILO (1,1) | Profili generati nel tempo |

Due cardinalità minime pari a 1 sono **requisiti di completezza** e non vincoli di inserimento:
un'organizzazione deve avere almeno un settore (OPERA_IN) e i ruoli obbligatori (INCARICO), ma i
dati vengono inseriti in momenti diversi. Per questo sono verificate dai controlli di qualità
bloccanti QC02 e QC01 al momento della validazione del profilo, invece che da un vincolo
che impedirebbe di inserire l'organizzazione prima dei suoi incarichi.

### Attributo derivato: la criticità effettiva

La criticità effettiva di un asset è il massimo fra:

1. la **criticità dichiarata**, cioè il massimo della terna riservatezza, integrità, disponibilità;
2. la **criticità derivata dai servizi** che l'asset supporta: la categoria del servizio, ridotta
   di un livello se il supporto è secondario (le due scale 1-4 sono allineate);
3. la **criticità ereditata** dagli asset che ne dipendono, direttamente o transitivamente, lungo
   il grafo DIPENDE_DA.

Il terzo punto è la scelta più caratterizzante del modello. Uno switch dichiarato di criticità media,
da cui dipende la piattaforma SCADA che governa la potabilizzazione, è di fatto critico: se si
guasta, si ferma il servizio. Censire le dipendenze permette di far emergere automaticamente
questi asset "nascosti", che un inventario compilato voce per voce tende a sottovalutare. Il dataset
di test contiene esattamente questo caso (asset `A-SW01`) e il controllo QC04 segnala che è critico
ma privo di responsabile.

### Vincoli non esprimibili nel diagramma

| Regola | Dove è implementata |
|---|---|
| Il sottosettore indicato in OPERA_IN appartiene al settore collegato | FK composta `(settore_codice, sottosettore_codice)` |
| Al più un settore principale per organizzazione | indice univoco parziale `ux_orgset_principale` |
| Un solo rappresentante legale, punto di contatto e sostituto per periodo | vincolo di esclusione `ex_incarico_ruolo_unico` (intervalli di date) |
| Il sostituto è una persona diversa dal punto di contatto | vincolo di esclusione `ex_incarico_pdc_distinti` |
| SUPPORTA, DIPENDE_DA, COPRE collegano entità della stessa organizzazione | trigger (errore NS001) |
| DIPENDE_DA è aciclica | trigger con visita del grafo (errore NS002) |
| Categoria diversa dalla pre-assegnata ⇒ motivazione obbligatoria | trigger (errore NS003) |
| Servizio del Perimetro ⇒ categoria ALTO; escluso dagli output ACN | CHECK `ck_servizio_perimetro`; filtro nelle viste |
| Criticità dichiarata ≥ alta ⇒ responsabile obbligatorio | CHECK `ck_asset_responsabile_critico` |
| Profilo inviato immutabile; storico append-only | trigger (errori NS004, NS005) |

## 1.5 Scelte di modellazione

**Dimensione temporale.** Le informazioni rilevanti cambiano nel tempo e ACN chiede lo stato a una
data. Il modello combina due tecniche: i *periodi di validità* (incarichi, date di attivazione e
dismissione degli asset, decorrenza e scadenza dei contratti) descrivono la realtà nel tempo;
lo *storico delle modifiche* registra invece l'evoluzione dei dati nel database. Tutte le viste
leggono la data di riferimento dal parametro di sessione `nis2.data_riferimento`, così lo stesso
codice produce il profilo "a oggi" o "al 30 giugno dell'anno scorso".

**Persone e fornitori condivisi.** Una stessa persona può essere referente di più organizzazioni
(per esempio il referente commerciale di un fornitore che è a sua volta soggetto NIS). Lo stesso
vale per i fornitori. Per questo PERSONA e FORNITORE non dipendono da ORGANIZZAZIONE: si evitano
duplicati e incoerenze.

**Asset come concetto unico.** Blocchi IP e nomi di dominio sono modellati come asset di tipo
dedicato invece che come entità separate. In questo modo partecipano al grafo delle dipendenze
(il portale web dipende dal dominio) e alla valutazione di criticità, e restano comunque estraibili
per la sezione "risorse Internet" del profilo.

**Minimizzazione dei dati personali.** Il codice fiscale delle persone è opzionale ed è esportato
solo per punto di contatto e sostituto, dove è richiesto. Per gli altri ruoli bastano nome, qualifica
e recapiti di lavoro (principio di minimizzazione, art. 5 del Regolamento (UE) 2016/679).

## 1.6 Dal modello concettuale allo schema logico

La **ristrutturazione** dello schema concettuale ha comportato queste decisioni.

- *Analisi delle ridondanze*: la criticità effettiva e la categoria pre-assegnata **non sono memorizzate**,
  ma calcolate da viste e funzioni. Restano così sempre coerenti con i dati da cui derivano; il costo
  di calcolo è trascurabile per inventari dell'ordine delle migliaia di asset (vedi `03_normalizzazione.md`).
- *Attributi composti e multivalore*: la sede legale è scomposta in indirizzo, CAP, comune e provincia;
  la terna R/I/D in tre colonne; i recapiti in colonne distinte.
- *Identificatori*: ogni entità del registro ha una chiave surrogata (`bigint` IDENTITY) e mantiene
  la chiave naturale come vincolo `UNIQUE`. Le tabelle di dominio usano come chiave primaria il
  codice naturale, stabile e leggibile nei dati.
- *Tipologie*: tipo di asset, tipo di fornitura e livelli di criticità, resi come attributi nel modello
  concettuale, diventano **tabelle di dominio** referenziate da FK.

La **traduzione** segue le regole consuete:

| Costrutto concettuale | Traduzione logica |
|---|---|
| Associazioni uno-a-molti (POSSIEDE, EROGA, STIPULA, FORNISCE, GENERA, COLLOCATO_IN, CATEGORIZZATO, responsabilità, referenti) | chiave esterna nella tabella dal lato "molti" |
| OPERA_IN (molti-a-molti con attributi) | tabella `organizzazione_settore` |
| INCARICO (ternaria storicizzata) | tabella `incarico` con periodo e vincoli di esclusione temporali |
| PREASSEGNA (ternaria) | tabella `categoria_predefinita` con chiave (macro-area, modello) |
| SUPPORTA, COPRE (molti-a-molti con attributo) | tabelle `servizio_asset`, `asset_fornitura` |
| DIPENDE_DA (ricorsiva) | tabella `dipendenza_asset` con due FK verso `asset` |

Lo schema logico risultante (senza le tabelle di dominio):

![Schema logico - nucleo](img/er_logico_nucleo.png)

Lo schema completo, comprese le tabelle di dominio, è in `img/er_logico.png` (e in formato vettoriale
`img/er_logico.svg`). Il dettaglio di ogni tabella e colonna è nel [data dictionary](02_data_dictionary.md).
