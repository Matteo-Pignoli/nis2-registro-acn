# 5. Linee guida d'uso

Questo documento è rivolto a chi popola e mantiene il registro: referenti NIS, responsabili dei
sistemi informativi, ufficio acquisti, funzione compliance.

## 5.1 Principi

1. **Il registro è la fonte unica.** I profili destinati ad ACN si generano dal registro, non si
   compilano a mano: una correzione va fatta sul dato, poi si rigenera il profilo.
2. **Si chiude, non si cancella.** Un asset dismesso si chiude con stato e data di dismissione, un
   incarico concluso con la data di fine, un contratto scaduto resta con la sua scadenza. Così si
   possono ricostruire i profili a date passate.
3. **Ogni scelta discrezionale è motivata.** Una categoria diversa da quella pre-assegnata richiede
   la motivazione, con il riferimento alla valutazione d'impatto che la sostiene.
4. **Il minimo indispensabile di dati personali.** Si raccolgono solo recapiti di lavoro. Il codice
   fiscale serve solo per punto di contatto e sostituto.

## 5.2 Popolamento iniziale

L'ordine consigliato rispetta le dipendenze fra i dati:

| Passo | Dati | Tabelle | Suggerimenti |
|---|---|---|---|
| 1 | Organizzazione e settori | `organizzazione`, `organizzazione_settore` | Indicare **un** settore principale: determina il modello di categorizzazione (Allegato 1 o 2) |
| 2 | Persone e incarichi | `persona`, `incarico` | Rappresentante legale, punto di contatto e referente CSIRT sono obbligatori (controllo QC01) |
| 3 | Asset | `asset` | Partire dai servizi e scendere verso le risorse che li sostengono; includere blocchi IP pubblici e domini |
| 4 | Dipendenze tra asset | `dipendenza_asset` | Censire almeno hosting, rete, alimentazione, autenticazione, backup |
| 5 | Servizi | `servizio`, `servizio_asset` | Collocare ogni servizio in una macro-area; collegare gli asset primari e secondari |
| 6 | Fornitori e contratti | `fornitore`, `contratto_fornitura`, `asset_fornitura` | Indicare referenti, clausole di sicurezza e localizzazione dei dati |

### Convenzioni di codifica

- Codici brevi, stabili e significativi, con un prefisso per tipologia: `SRV-`, `NET-`, `APP-` per
  gli asset, `S-` per i servizi, `C-` per i contratti. Il codice non deve cambiare quando cambia la
  denominazione.
- Le denominazioni devono essere comprensibili a chi legge il profilo senza conoscere
  l'organizzazione (niente sigle interne non spiegate).
- Gli identificativi tecnici (hostname, FQDN, notazione CIDR) servono a riconciliare il registro
  con gli strumenti di inventario automatico.

### Valutare riservatezza, integrità e disponibilità

La terna R/I/D si valuta sulla scala 1-4 dei livelli di criticità, chiedendosi quale sarebbe l'effetto
di una violazione della singola proprietà:

| Livello | Criterio indicativo |
|---|---|
| 1 Bassa | effetti trascurabili o facilmente recuperabili |
| 2 Media | effetti limitati a processi interni non essenziali |
| 3 Alta | effetti significativi su servizi rilevanti, su dati personali o su terzi |
| 4 Critica | interruzione di servizi essenziali, rischi per la sicurezza fisica o sanzioni gravi |

Non serve "gonfiare" i valori delle componenti infrastrutturali (switch, alimentazione, virtualizzazione):
la criticità **ereditata** lungo il grafo delle dipendenze li porta automaticamente al livello
corretto. Conviene invece dichiarare con cura i servizi e i dati.

### Categorizzare i servizi

1. Individuare la macro-area. Il riferimento è la descrizione ufficiale del modello ACN; quelle in
   tabella `macro_area` sono sintesi.
2. Il sistema propone la categoria pre-assegnata in base al modello applicabile (vista `v_servizi_erogati`).
3. Se la valutazione d'impatto porta a una categoria diversa, indicarla con la motivazione e il
   riferimento al documento di valutazione (es. "BIA-2026-01 del 15/04/2026").
4. I servizi inclusi nel Perimetro di sicurezza nazionale cibernetica vanno marcati con
   `soggetto_perimetro = true`. Sono esclusi dai documenti ACN ma contribuiscono alla criticità
   degli asset.

## 5.3 Ciclo annuale di comunicazione ad ACN

La finestra per la comunicazione dell'elenco categorizzato va **dal 1° maggio al 30 giugno** di ogni
anno. Il flusso proposto, con i ruoli applicativi che se ne occupano:

| Quando | Attività | Chi | Strumento |
|---|---|---|---|
| marzo-aprile | Revisione del registro: nuovi asset e servizi, dismissioni, contratti rinnovati o scaduti, variazioni dei referenti | redazione | tabelle del registro |
| aprile | Correzione dei controlli di qualità: i BLOCCANTI impediscono la validazione, gli AVVISI vanno valutati | redazione | `v_controlli_qualita`, `sql/query/06_...` |
| entro maggio | Generazione della bozza del profilo | redazione | `fn_genera_profilo(org, tipo)` |
| entro maggio | Revisione della bozza e validazione | approvazione | `fn_valida_profilo(id)` |
| entro il 30 giugno | Comunicazione sulla piattaforma NIS di ACN, usando i CSV come base per la compilazione | referente NIS | `fn_profilo_acn_csv`, `fn_elenco_categorizzato_csv` |
| dopo l'invio | Registrazione degli estremi della ricevuta | approvazione | `fn_registra_invio(id, protocollo)` |

Esempio in SQL:

```sql
SET nis2.data_riferimento = '2026-06-30';

-- 1. controlli (devono sparire tutti i BLOCCANTI)
SELECT * FROM nis2.v_controlli_qualita q
  JOIN nis2.organizzazione o ON o.id = q.organizzazione_id
 WHERE o.codice_fiscale = '09900110018';

-- 2. bozza (ruolo nis2_redazione)
SELECT nis2.fn_genera_profilo(id, 'CATEGORIZZAZIONE') FROM nis2.organizzazione WHERE codice_fiscale = '09900110018';

-- 3. validazione (ruolo nis2_approvazione): rigenera e confronta, verifica l'impronta e i controlli
SELECT nis2.fn_valida_profilo(<id>);

-- 4. dopo l'invio sulla piattaforma
SELECT nis2.fn_registra_invio(<id>, 'estremi della ricevuta');
```

**Tipi di comunicazione** gestiti da `fn_genera_profilo`:

| Tipo | Sezioni incluse |
|---|---|
| `PROFILO_COMPLETO` | anagrafica, punti di contatto, risorse Internet, servizi, asset critici, terze parti |
| `AGGIORNAMENTO_ANNUALE` | anagrafica, punti di contatto, risorse Internet |
| `CATEGORIZZAZIONE` | elenco categorizzato di attività e servizi, con le intestazioni del modello ACN |

> **Importante.** I CSV prodotti sono **documenti di supporto** alla compilazione e alla conservazione
> di ciò che è stato comunicato. Non sono un formato di importazione ufficiale della piattaforma ACN.
> La comunicazione avviene secondo le modalità previste dalla piattaforma NIS, che vanno verificate
> a ogni campagna. Se ACN pubblicasse un tracciato di importazione, basterebbe adattare le funzioni
> CSV: le viste sottostanti restano invariate.

### Variazioni in corso d'anno

Le variazioni dei punti di contatto e dei dati identificativi vanno registrate subito nel registro,
chiudendo l'incarico uscente e aprendo quello entrante, e comunicate ad ACN nei termini previsti.
I vincoli del database impediscono di avere due punti di contatto sovrapposti nello stesso periodo.

## 5.4 Manutenzione periodica

| Frequenza | Attività |
|---|---|
| a ogni variazione | aggiornare incarichi, asset, servizi e contratti coinvolti |
| mensile | esaminare gli AVVISI (QC04-QC09), in particolare contratti scaduti ancora associati ad asset in esercizio (QC08) |
| semestrale | riconciliare gli asset con gli strumenti di inventario automatico, usando l'identificativo tecnico |
| annuale | ciclo di comunicazione (5.3); revisione delle valutazioni R/I/D e delle motivazioni di scostamento |
| a ogni nuovo provvedimento ACN | aggiornare le tabelle di dominio con una migrazione (vedi `04_deploy.md`) |

## 5.5 Controlli di qualità

| Codice | Gravità | Condizione |
|---|---|---|
| QC01 | BLOCCANTE | ruolo obbligatorio (rappresentante legale, punto di contatto, referente CSIRT) senza titolare alla data |
| QC02 | BLOCCANTE | settore principale non indicato (il modello di categorizzazione non è determinabile) |
| QC03 | BLOCCANTE | categoria diversa dalla pre-assegnata senza motivazione |
| QC04 | AVVISO | asset critico senza responsabile (tipicamente per criticità ereditata) |
| QC05 | AVVISO | fornitura critica senza clausole contrattuali di sicurezza |
| QC06 | AVVISO | dati trattati fuori dallo Spazio economico europeo |
| QC07 | AVVISO | servizio senza asset di supporto censiti |
| QC08 | AVVISO | contratto scaduto ancora associato ad asset in esercizio |
| QC09 | AVVISO | punto di contatto o sostituto senza codice fiscale |

## 5.6 Codici di errore applicativi

Oltre agli errori standard di PostgreSQL (23503 chiave esterna, 23505 unicità, 23514 CHECK,
23P01 esclusione), trigger e funzioni sollevano errori della classe `NS`:

| Codice | Significato | Come intervenire |
|---|---|---|
| NS001 | collegamento fra oggetti di organizzazioni diverse | collegare solo asset, servizi e contratti della stessa organizzazione |
| NS002 | la dipendenza creerebbe un ciclo nel grafo | rivedere il verso della dipendenza (chi *usa* chi) |
| NS003 | categoria diversa dalla pre-assegnata senza motivazione | inserire la motivazione con il riferimento alla valutazione d'impatto |
| NS004 | operazione non ammessa sullo stato del profilo | un profilo inviato è immutabile: generarne una nuova versione |
| NS005 | tentativo di modificare o cancellare lo storico | lo storico è in sola aggiunta |
| NS006 | tentativo di spostare un oggetto in un'altra organizzazione | creare un nuovo oggetto nell'organizzazione corretta |
| NS007 | conflitto di versione (modifica concorrente) | rileggere il record e ripetere la modifica |
| NS008 | profilo non validabile per controlli bloccanti | risolvere i controlli elencati nel messaggio |
| NS009 | profilo non allineato ai dati o impronta non corrispondente | rigenerare il profilo |

## 5.7 Sicurezza e protezione dei dati

Il registro descrive i punti deboli dell'organizzazione (asset critici, dipendenze, fornitori) e
contiene dati personali: va protetto come un'informazione riservata.

- **Accessi**: utenze nominative, membri dei ruoli applicativi. Niente utenze condivise o, se
  inevitabili, impostazione di `nis2.utente` per tracciare la persona reale.
- **Connessioni** cifrate (TLS) e autenticazione `scram-sha-256` in `pg_hba.conf`.
- **Backup** cifrati, con accesso ristretto e prove di ripristino periodiche.
- **Esportazioni CSV**: da trattare con la stessa riservatezza del database; non conservarle in
  cartelle condivise. Le funzioni CSV neutralizzano i valori che un foglio di calcolo interpreterebbe
  come formule (protezione dalla *CSV injection*).
- **Dati personali**: base giuridica nell'obbligo legale (art. 6, par. 1, lett. c, del Regolamento
  (UE) 2016/679); informare le persone designate; alla cessazione dell'incarico i dati restano nello
  storico per finalità di accountability, per il periodo definito dalla politica di conservazione.
- **Dati di test**: il dataset simulato usa identificativi volutamente non validi, domini `.example`
  e indirizzi IP di documentazione. Non va mai caricato in un database di produzione.
