#!/usr/bin/env python3
"""
Registro NIS2 / ACN - genera_dati_test.py

Genera:
  sql/06_dati_test.sql            dataset simulato (3 organizzazioni fittizie)
  sql/test/01_valori_attesi.sql   risultati attesi delle viste, calcolati in Python

Perché un generatore:
  1. i dati sono validati PRIMA del caricamento con le stesse regole dello schema
     (CHECK, unicità, FK, vincoli di esclusione, coerenza tra organizzazioni, DAG,
     motivazione degli scostamenti), così il seed non fallisce a metà;
  2. i valori attesi dei test sono calcolati con un'implementazione indipendente
     (Python) della logica delle viste SQL: i test confrontano due implementazioni.

Tutti i dati sono fittizi:
  - partite IVA e codici fiscali hanno la cifra/carattere di controllo volutamente
    ERRATO (non possono coincidere con soggetti reali);
  - i domini usano il TLD riservato ".example" (RFC 2606);
  - gli indirizzi IP appartengono ai blocchi di documentazione (RFC 5737).

Uso:  python3 tools/genera_dati_test.py
"""
from __future__ import annotations

import re
from collections import defaultdict
from datetime import date
from pathlib import Path

RADICE = Path(__file__).resolve().parent.parent
D1 = "2025-06-30"   # data di riferimento del profilo 2025 (storico)
D2 = "2026-06-30"   # data di riferimento dei test (finestra 1/5 - 30/6/2026)


# =============================================================================
# Identificativi fittizi (volutamente non validi al controllo)
# =============================================================================
def piva_fittizia(base10: str) -> str:
    """Partita IVA di 11 cifre con cifra di controllo errata."""
    assert len(base10) == 10 and base10.isdigit()
    s = 0
    for i, c in enumerate(base10):
        n = int(c)
        if i % 2 == 1:
            n *= 2
            if n > 9:
                n -= 9
        s += n
    corretta = (10 - s % 10) % 10
    return base10 + str((corretta + 1) % 10)


_DISPARI = dict(zip("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ",
                    [1, 0, 5, 7, 9, 13, 15, 17, 19, 21,
                     1, 0, 5, 7, 9, 13, 15, 17, 19, 21, 2, 4, 18, 20, 11, 3, 6, 8, 12, 14, 16, 10, 22, 25, 24, 23]))


def _carattere_controllo(cf15: str) -> str:
    s = 0
    for i, c in enumerate(cf15):
        if i % 2 == 0:        # posizioni dispari (1-based)
            s += _DISPARI[c]
        else:
            s += int(c) if c.isdigit() else ord(c) - 65
    return chr(65 + s % 26)


def cf_fittizio(cognome: str, nome: str, anno: int, mese: int, giorno: int, femmina: bool) -> str:
    """Codice fiscale sintatticamente corretto, comune inesistente (Z999) e controllo errato."""
    def lettere(s: str) -> str:
        s = re.sub(r"[^A-Z]", "", s.upper())
        cons = [c for c in s if c not in "AEIOU"]
        voc = [c for c in s if c in "AEIOU"]
        return "".join(cons + voc + ["X", "X", "X"])[:3]
    mesi = "ABCDEHLMPRST"
    gg = giorno + (40 if femmina else 0)
    cf15 = f"{lettere(cognome)}{lettere(nome)}{anno % 100:02d}{mesi[mese - 1]}{gg:02d}Z999"
    corretto = _carattere_controllo(cf15)
    return cf15 + chr(65 + (ord(corretto) - 65 + 1) % 26)


# =============================================================================
# DATI DI DOMINIO (devono coincidere con 05_seed_domini.sql)
# =============================================================================
SETTORE_MODELLO = {
    "ENERGIA": "ALL1", "TRASPORTI": "ALL1", "BANCARIO": "ALL2", "MERC_FIN": "ALL2", "SANITA": "ALL1",
    "ACQUA_POT": "ALL1", "ACQUE_REF": "ALL1", "INFR_DIG": "ALL2", "SERV_TIC": "ALL2", "SPAZIO": "ALL1",
    "POSTALI": "ALL1", "RIFIUTI": "ALL1", "CHIMICA": "ALL1", "ALIMENTI": "ALL1", "FABBRIC": "ALL1",
    "SERV_DIG": "ALL2", "RICERCA": "ALL2", "PA_CENTR": "ALL2", "PA_REG": "ALL2", "PA_LOC": "ALL2",
    "PA_ALTRI": "ALL2", "TPL": "ALL1", "ISTRUZ": "ALL2", "CULTURA": "ALL2", "INHOUSE": "ALL2",
}
SOTTOSETTORE_SETTORE = {"FB_MACCH": "FABBRIC", "EN_ELETT": "ENERGIA", "TR_AEREO": "TRASPORTI"}
PREDEFINITA = {
    ("MA01", "ALL1"): "ALTO", ("MA01", "ALL2"): "ALTO",
    ("MA02", "ALL1"): "MEDIO", ("MA02", "ALL2"): "MEDIO",
    ("MA03", "ALL1"): "MEDIO", ("MA03", "ALL2"): "MEDIO",
    ("MA04", "ALL1"): "BASSO", ("MA04", "ALL2"): "BASSO",
    ("MA05", "ALL1"): "BASSO", ("MA05", "ALL2"): "BASSO",
    ("MA06", "ALL1"): "BASSO", ("MA06", "ALL2"): "BASSO",
    ("MA07", "ALL1"): "BASSO", ("MA07", "ALL2"): "MINIMO",
    ("MA08", "ALL1"): "MINIMO", ("MA08", "ALL2"): "MINIMO",
    ("MA09", "ALL1"): "MINIMO", ("MA09", "ALL2"): "MINIMO",
    ("MA10", "ALL1"): "MINIMO", ("MA10", "ALL2"): "MINIMO",
}
LIVELLO_CATEGORIA = {"MINIMO": 1, "BASSO": 2, "MEDIO": 3, "ALTO": 4}
RUOLI_OBBLIGATORI = ["RAPPR_LEGALE", "PDC", "REF_CSIRT"]
RUOLI = {"RAPPR_LEGALE", "PDC", "SPDC", "REF_CSIRT", "SREF_CSIRT", "ORG_AMM", "RESP_SIC", "DPO"}
TIPI_ASSET = {"HW", "OT", "SW", "RETE", "SERV_CLOUD", "DATI", "INFRA_FISICA", "IP_PUBBLICO", "DOMINIO"}
TIPI_FORNITURA = {"CLOUD_IAAS", "CLOUD_SAAS", "HOSTING", "CONNETTIVITA", "MSSP", "SVILUPPO_SW",
                  "LICENZA_SW", "MANUT_HW", "CONSULENZA"}
PAESI_SEE = set("AT BE BG CY CZ DE DK EE ES FI FR GR HR HU IE IT LT LU LV MT NL PL PT RO SE SI SK IS LI NO".split())

RE_EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$", re.I)
RE_TEL = re.compile(r"^\+?[0-9 ]{6,20}$")
RE_CF_PERSONA = re.compile(r"^[A-Z]{6}[0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{2}[A-Z][0-9LMNPQRSTUV]{3}[A-Z]$")

# =============================================================================
# DATASET
# =============================================================================
CF_A = piva_fittizia("0990011001")   # Acquedotto Sabino
CF_B = piva_fittizia("0990022002")   # CloudNova
CF_C = piva_fittizia("0990033003")   # Meccanica Tirrena

ORGANIZZAZIONI = [
    dict(cf=CF_A, denominazione="Acquedotto Sabino Servizi Idrici S.p.A.", tipo="ESSENZIALE", dimensione="GRANDE",
         indirizzo="Via delle Sorgenti 12", cap="02100", comune="Rieti", provincia="RI",
         pec="protocollo@pec.acquedotto-sabino.example", email="nis@acquedotto-sabino.example",
         telefono="+39 0746 000100", inclusione="2025-04-15",
         settori=[("ACQUA_POT", None, True), ("ACQUE_REF", None, False)]),
    dict(cf=CF_B, denominazione="CloudNova Data Center S.p.A.", tipo="ESSENZIALE", dimensione="MEDIA",
         indirizzo="Viale dell'Innovazione 40", cap="20126", comune="Milano", provincia="MI",
         pec="cloudnova@pec.cloudnova.example", email="compliance@cloudnova.example",
         telefono="+39 02 0000200", inclusione="2025-04-15",
         settori=[("INFR_DIG", None, True), ("SERV_TIC", None, False)]),
    dict(cf=CF_C, denominazione="Meccanica Tirrena S.r.l.", tipo="IMPORTANTE", dimensione="MEDIA",
         indirizzo="Via del Porto 8", cap="04100", comune="Latina", provincia="LT",
         pec="meccanicatirrena@pec.meccanica-tirrena.example", email="info@meccanica-tirrena.example",
         telefono="+39 0773 000300", inclusione="2025-04-15",
         settori=[("FABBRIC", "FB_MACCH", True)]),
]

# chiave -> persona  (cf=None: codice fiscale non raccolto, principio di minimizzazione)
P = {}


def persona(chiave, nome, cognome, email, qualifica, telefono=None, cf=None):
    P[chiave] = dict(nome=nome, cognome=cognome, email=email, qualifica=qualifica, telefono=telefono, cf=cf)


# Acquedotto Sabino
persona("A_RL",   "Maria",   "Rossi",   "maria.rossi@acquedotto-sabino.example",   "Amministratrice delegata", "+39 0746 000101", cf_fittizio("Rossi", "Maria", 1968, 3, 14, True))
persona("A_PDC",  "Luca",    "Bianchi", "luca.bianchi@acquedotto-sabino.example",  "Responsabile sistemi informativi", "+39 0746 000102", cf_fittizio("Bianchi", "Luca", 1979, 7, 2, False))
persona("A_SPDC", "Giulia",  "Verdi",   "giulia.verdi@acquedotto-sabino.example",  "Specialista sicurezza ICT", "+39 0746 000103", cf_fittizio("Verdi", "Giulia", 1988, 11, 23, True))
persona("A_CISO", "Marco",   "Neri",    "marco.neri@acquedotto-sabino.example",    "Chief Information Security Officer", "+39 0746 000104")
persona("A_OT",   "Anna",    "Galli",   "anna.galli@acquedotto-sabino.example",    "Responsabile telecontrollo e automazione", "+39 0746 000105")
persona("A_COMM", "Paolo",   "Conti",   "paolo.conti@acquedotto-sabino.example",   "Responsabile area clienti")
persona("A_HR",   "Laura",   "Ricci",   "laura.ricci@acquedotto-sabino.example",   "Responsabile risorse umane")
persona("A_DPO",  "Sara",    "Marino",  "sara.marino@acquedotto-sabino.example",   "Responsabile della protezione dei dati")
persona("A_PDC_OLD", "Roberto", "Ferri", "roberto.ferri@acquedotto-sabino.example", "Responsabile ICT (fino a giugno 2025)", "+39 0746 000109", cf_fittizio("Ferri", "Roberto", 1961, 1, 30, False))
# CloudNova
persona("B_RL",   "Stefano", "Greco",    "stefano.greco@cloudnova.example",    "Amministratore delegato", "+39 02 0000201", cf_fittizio("Greco", "Stefano", 1972, 5, 9, False))
persona("B_PDC",  "Elena",   "Costa",    "elena.costa@cloudnova.example",      "Head of Compliance", "+39 02 0000202", cf_fittizio("Costa", "Elena", 1983, 9, 17, True))
persona("B_SPDC", "Davide",  "Rizzo",    "davide.rizzo@cloudnova.example",     "Security engineer", "+39 02 0000203")   # senza CF -> QC09
persona("B_CISO", "Chiara",  "Fontana",  "chiara.fontana@cloudnova.example",   "Chief Information Security Officer", "+39 02 0000204")
persona("B_OPS",  "Alessandro", "Moretti", "alessandro.moretti@cloudnova.example", "Responsabile operations data center")
persona("B_COMM", "Federica", "Leone",   "federica.leone@cloudnova.example",   "Customer success manager", "+39 02 0000206")
# Meccanica Tirrena
persona("C_RL",   "Francesco", "Serra",     "francesco.serra@meccanica-tirrena.example",     "Amministratore unico", "+39 0773 000301", cf_fittizio("Serra", "Francesco", 1965, 4, 4, False))
persona("C_PDC",  "Valentina", "Lombardi",  "valentina.lombardi@meccanica-tirrena.example",  "Responsabile qualità e IT", "+39 0773 000302", cf_fittizio("Lombardi", "Valentina", 1985, 2, 11, True))
persona("C_PROD", "Giorgio",   "Barbieri",  "giorgio.barbieri@meccanica-tirrena.example",    "Responsabile di produzione")
persona("C_UFF",  "Martina",   "Pellegrini", "martina.pellegrini@meccanica-tirrena.example", "Responsabile commerciale")
# Referenti dei fornitori
persona("F_NIMBUS",  "Jean",   "Muller",   "jean.muller@nimbus-cloud.example",            "Account manager", "+352 000 0001")
persona("F_TELE",    "Carlo",  "Ferrara",  "carlo.ferrara@telerete.example",             "Key account manager", "+39 06 0000401")
persona("F_SECUR",   "Irene",  "Gatti",    "irene.gatti@securops.example",               "Service delivery manager", "+39 06 0000402")
persona("F_AQUA",    "Nicola", "Esposito", "nicola.esposito@aquasoft.example",           "Project manager", "+39 06 0000403")
persona("F_ATL",     "John",   "Carter",   "john.carter@atlantic-saas.example",          "Customer success manager", "+1 555 0000404")
persona("F_ELETT",   "Simone", "Ruggiero", "simone.ruggiero@elettroimpianti-laziali.example", "Responsabile assistenza", "+39 0746 000405")
persona("F_INDAUTO", "Klaus",  "Weber",    "klaus.weber@industrial-automation.example",  "Service engineer", "+49 89 0000406")

FORNITORI = {
    "NIMBUS":    dict(denominazione="Nimbus Cloud Europe S.A.", paese="LU", idf="LU99000001", sito="https://www.nimbus-cloud.example", iso=True),
    "TELERETE":  dict(denominazione="TeleRete Italia S.p.A.", paese="IT", idf=piva_fittizia("0990044004"), sito="https://www.telerete.example", iso=True),
    "SECUROPS":  dict(denominazione="SecurOps S.r.l.", paese="IT", idf=piva_fittizia("0990055005"), sito="https://www.securops.example", iso=True),
    "AQUASOFT":  dict(denominazione="AquaSoft S.r.l.", paese="IT", idf=piva_fittizia("0990066006"), sito=None, iso=False),
    "ATLANTIC":  dict(denominazione="Atlantic SaaS Inc.", paese="US", idf="US-EIN-99-0000001", sito="https://www.atlantic-saas.example", iso=True),
    "ELETTRO":   dict(denominazione="Elettroimpianti Laziali S.r.l.", paese="IT", idf=piva_fittizia("0990077007"), sito=None, iso=False),
    "CLOUDNOVA": dict(denominazione="CloudNova Data Center S.p.A.", paese="IT", idf=CF_B, sito="https://www.cloudnova.example", iso=True),
    "INDAUTO":   dict(denominazione="Industrial Automation GmbH", paese="DE", idf="DE999000001", sito="https://www.industrial-automation.example", iso=True),
}

# (org, persona, ruolo, inizio, fine, atto)
INCARICHI = [
    (CF_A, "A_RL",   "RAPPR_LEGALE", "2023-01-01", None, "Delibera CdA del 12/12/2022"),
    (CF_A, "A_RL",   "ORG_AMM",      "2023-01-01", None, "Delibera CdA del 12/12/2022"),
    (CF_A, "A_SPDC", "SPDC",         "2024-12-01", None, "Designazione del 25/11/2024"),
    (CF_A, "A_CISO", "RESP_SIC",     "2024-01-01", None, "Ordine di servizio 3/2024"),
    (CF_A, "A_CISO", "REF_CSIRT",    "2025-05-01", None, "Designazione del 28/04/2025"),
    (CF_A, "A_SPDC", "SREF_CSIRT",   "2025-05-01", None, "Designazione del 28/04/2025"),
    (CF_A, "A_DPO",  "DPO",          "2018-05-25", None, "Atto di nomina del 20/05/2018"),
    # Avvicendamento del punto di contatto: inserito aperto e poi chiuso con UPDATE (vedi sotto)
    (CF_A, "A_PDC_OLD", "PDC",       "2024-12-01", None, "Designazione del 25/11/2024"),
    (CF_B, "B_RL",   "RAPPR_LEGALE", "2022-06-01", None, "Statuto e verbale CdA del 30/05/2022"),
    (CF_B, "B_PDC",  "PDC",          "2024-12-15", None, "Designazione del 10/12/2024"),
    (CF_B, "B_SPDC", "SPDC",         "2024-12-15", None, "Designazione del 10/12/2024"),
    (CF_B, "B_CISO", "REF_CSIRT",    "2025-05-01", None, "Designazione del 29/04/2025"),
    (CF_B, "B_CISO", "RESP_SIC",     "2023-03-01", None, "Ordine di servizio 7/2023"),
    (CF_C, "C_RL",   "RAPPR_LEGALE", "2019-01-01", None, "Atto costitutivo"),
    (CF_C, "C_PDC",  "PDC",          "2025-01-10", None, "Designazione del 08/01/2025"),
    # Meccanica Tirrena non ha designato il referente CSIRT -> controllo bloccante QC01
]
CAMBIO_PDC = dict(org=CF_A, uscente="A_PDC_OLD", fine="2025-06-30", entrante="A_PDC", inizio="2025-07-01",
                  atto="Designazione del 20/06/2025")

# (org, codice, denominazione, descrizione, tipo, R, I, D, responsabile, identificativo, ubicazione, stato, attivazione, dismissione)
ASSET = [
    # --- Acquedotto Sabino
    (CF_A, "A-DC01",  "Data center primario", "Locale tecnico principale presso la sede di Rieti", "INFRA_FISICA", 2, 3, 4, "A_PDC", None, "Rieti, Via delle Sorgenti 12", "ATTIVO", "2015-03-01", None),
    (CF_A, "A-UPS01", "Gruppi di continuità e generatore", "UPS e gruppo elettrogeno a servizio del data center e della rete di telecontrollo", "INFRA_FISICA", 1, 2, 4, "A_PDC", None, "Rieti, Via delle Sorgenti 12", "ATTIVO", "2015-03-01", None),
    (CF_A, "A-NET01", "Rete MPLS di telecontrollo", "Collegamenti tra centro di controllo, impianti e serbatoi", "RETE", 2, 4, 4, "A_OT", None, "Territorio servito", "ATTIVO", "2018-09-01", None),
    (CF_A, "A-SW01",  "Switch di core della rete di telecontrollo", "Apparato di commutazione centrale della rete OT", "HW", 1, 2, 2, None, "sw-core-01.ot.local", "Rieti, Via delle Sorgenti 12", "ATTIVO", "2019-05-01", None),
    (CF_A, "A-SRV01", "Cluster di virtualizzazione", "Cluster di produzione che ospita SCADA, historian e servizi interni", "HW", 3, 3, 4, "A_PDC", "vcl-prod-01", "Rieti, Via delle Sorgenti 12", "ATTIVO", "2020-01-15", None),
    (CF_A, "A-SCADA", "Piattaforma SCADA di telecontrollo", "Supervisione e comando degli impianti di captazione, potabilizzazione e distribuzione", "OT", 3, 4, 4, "A_OT", "scada.ot.local", "Rieti, centro di controllo", "ATTIVO", "2020-06-01", None),
    (CF_A, "A-PLC01", "PLC degli impianti di potabilizzazione", "Controllori logici degli impianti di trattamento", "OT", 2, 4, 4, "A_OT", None, "Impianti di potabilizzazione", "ATTIVO", "2017-10-01", None),
    (CF_A, "A-HIST",  "Historian dei dati di processo", "Archivio delle serie storiche di processo", "DATI", 2, 3, 3, "A_OT", "historian.ot.local", "Rieti, Via delle Sorgenti 12", "ATTIVO", "2021-02-01", None),
    (CF_A, "A-AD",    "Directory e gestione delle identità", "Servizio di directory e autenticazione centralizzata", "SW", 3, 3, 3, "A_CISO", "ad.acquedotto-sabino.example", "Rieti, Via delle Sorgenti 12", "ATTIVO", "2016-01-01", None),
    (CF_A, "A-BKP",   "Piattaforma di backup e replica", "Backup dei sistemi e replica verso il sito di disaster recovery", "SW", 3, 3, 2, "A_PDC", None, "Rieti e cloud (DR)", "ATTIVO", "2021-09-01", None),
    (CF_A, "A-SIEM",  "SIEM e raccolta log", "Raccolta e correlazione degli eventi di sicurezza per il SOC gestito", "SERV_CLOUD", 3, 3, 2, "A_CISO", None, "Fornitore MSSP", "ATTIVO", "2024-03-01", None),
    (CF_A, "A-CRM",   "CRM e fatturazione utenze", "Piattaforma SaaS di gestione clienti e fatturazione", "SERV_CLOUD", 4, 3, 3, "A_COMM", None, "Cloud del fornitore", "ATTIVO", "2022-01-10", None),
    (CF_A, "A-DBUT",  "Anagrafica utenze e letture", "Base dati delle utenze e delle letture dei contatori", "DATI", 4, 3, 2, "A_COMM", None, "Rieti, Via delle Sorgenti 12", "ATTIVO", "2022-01-10", None),
    (CF_A, "A-WEB",   "Portale web clienti", "Sportello online per pratiche e pagamenti", "SW", 2, 2, 2, None, "www.acquedotto-sabino.example", "Rieti, Via delle Sorgenti 12", "ATTIVO", "2022-05-01", None),
    (CF_A, "A-MAIL",  "Posta elettronica", "Servizio di posta elettronica in SaaS", "SERV_CLOUD", 2, 2, 2, None, None, "Cloud del fornitore", "ATTIVO", "2019-01-01", None),
    (CF_A, "A-IP01",  "Blocco IP pubblico della sede", "Indirizzi pubblici per servizi esposti", "IP_PUBBLICO", 1, 2, 2, None, "203.0.113.0/28", None, "ATTIVO", "2018-01-01", None),
    (CF_A, "A-DOM01", "Dominio istituzionale", "Dominio per sito, posta e servizi online", "DOMINIO", 1, 3, 3, "A_PDC", "acquedotto-sabino.example", None, "ATTIVO", "2010-01-01", None),
    (CF_A, "A-OLD",   "Server di telecontrollo legacy", "Vecchio server SCADA sostituito dalla nuova piattaforma", "HW", 3, 3, 3, "A_OT", "scada-old.ot.local", "Rieti, Via delle Sorgenti 12", "DISMESSO", "2012-01-01", "2025-12-31"),
    # --- CloudNova
    (CF_B, "B-DCMI",  "Data center di Milano", "Sito primario tier III", "INFRA_FISICA", 2, 3, 4, "B_OPS", None, "Milano", "ATTIVO", "2016-09-01", None),
    (CF_B, "B-DCRM",  "Data center di Roma", "Sito di disaster recovery", "INFRA_FISICA", 2, 3, 3, "B_OPS", None, "Roma", "ATTIVO", "2019-03-01", None),
    (CF_B, "B-NET",   "Backbone di rete e peering", "Rete di trasporto, peering e accesso Internet", "RETE", 2, 4, 4, "B_OPS", None, "Milano e Roma", "ATTIVO", "2016-09-01", None),
    (CF_B, "B-VIRT",  "Piattaforma di virtualizzazione multi-tenant", "Infrastruttura IaaS erogata ai clienti", "SW", 4, 4, 4, "B_OPS", "iaas.cloudnova.example", "Milano", "ATTIVO", "2018-01-15", None),
    (CF_B, "B-REPL",  "Replica geografica", "Replica sincrona e asincrona verso il sito di DR", "RETE", 2, 3, 3, "B_OPS", None, "Milano - Roma", "ATTIVO", "2019-03-01", None),
    (CF_B, "B-PORT",  "Portale clienti e provisioning", "Self-service per ordini, provisioning e ticket", "SW", 3, 3, 3, "B_COMM", "portal.cloudnova.example", "Milano", "ATTIVO", "2020-02-01", None),
    (CF_B, "B-DBCLI", "Anagrafica e contratti clienti", "Base dati clienti, contratti e fatturazione", "DATI", 4, 3, 2, "B_COMM", None, "Milano", "ATTIVO", "2020-02-01", None),
    (CF_B, "B-NOC",   "Sistema di monitoraggio NOC", "Monitoraggio di impianti, rete e piattaforme", "SW", 2, 3, 3, "B_OPS", None, "Milano", "ATTIVO", "2017-05-01", None),
    (CF_B, "B-IP",    "Blocco IP pubblico clienti", "Indirizzi assegnati ai servizi dei clienti", "IP_PUBBLICO", 1, 3, 4, "B_OPS", "198.51.100.0/24", None, "ATTIVO", "2016-09-01", None),
    (CF_B, "B-DOM",   "Dominio aziendale", "Dominio per portale e posta", "DOMINIO", 1, 3, 3, "B_PDC", "cloudnova.example", None, "ATTIVO", "2015-01-01", None),
    (CF_B, "B-HR",    "Gestionale paghe", "Applicazione SaaS per paghe e presenze", "SERV_CLOUD", 3, 2, 2, "B_RL", None, "Cloud del fornitore", "ATTIVO", "2021-01-01", None),
    # --- Meccanica Tirrena
    (CF_C, "C-ERP",   "ERP gestionale", "ERP ospitato presso il data center del fornitore", "SERV_CLOUD", 3, 3, 3, "C_PDC", None, "Data center del fornitore", "ATTIVO", "2024-01-01", None),
    (CF_C, "C-MES",   "MES di reparto", "Manufacturing execution system", "SW", 2, 3, 3, "C_PROD", None, "Stabilimento di Latina", "ATTIVO", "2021-04-01", None),
    (CF_C, "C-CNC",   "Centri di lavoro a controllo numerico", "Macchine utensili CNC e relativi controllori", "OT", 1, 3, 4, "C_PROD", None, "Stabilimento di Latina", "ATTIVO", "2019-06-01", None),
    (CF_C, "C-NAS",   "File server progetti CAD", "Archivio dei disegni e dei progetti dei clienti", "DATI", 4, 3, 2, "C_PDC", None, "Stabilimento di Latina", "ATTIVO", "2018-02-01", None),
    (CF_C, "C-NET",   "Rete di stabilimento", "Rete di ufficio e di reparto", "RETE", 1, 2, 3, "C_PDC", None, "Stabilimento di Latina", "ATTIVO", "2018-02-01", None),
    (CF_C, "C-DOM",   "Dominio aziendale", "Dominio per sito e posta", "DOMINIO", 1, 2, 2, None, "meccanica-tirrena.example", None, "ATTIVO", "2012-01-01", None),
]

# (org, asset dipendente, asset richiesto, tipo)
DIPENDENZE = [
    (CF_A, "A-SCADA", "A-SRV01", "HOSTING"), (CF_A, "A-SCADA", "A-NET01", "RETE"),
    (CF_A, "A-SCADA", "A-SW01", "RETE"),     (CF_A, "A-SCADA", "A-AD", "AUTENTICAZIONE"),
    (CF_A, "A-PLC01", "A-NET01", "RETE"),    (CF_A, "A-HIST", "A-SRV01", "HOSTING"),
    (CF_A, "A-HIST", "A-SCADA", "DATI"),     (CF_A, "A-SRV01", "A-DC01", "HOSTING"),
    (CF_A, "A-SRV01", "A-BKP", "BACKUP"),    (CF_A, "A-BKP", "A-DC01", "HOSTING"),
    (CF_A, "A-DC01", "A-UPS01", "ALIMENTAZIONE"), (CF_A, "A-NET01", "A-UPS01", "ALIMENTAZIONE"),
    (CF_A, "A-AD", "A-SRV01", "HOSTING"),    (CF_A, "A-DBUT", "A-SRV01", "HOSTING"),
    (CF_A, "A-CRM", "A-DBUT", "DATI"),       (CF_A, "A-WEB", "A-CRM", "APPLICATIVA"),
    (CF_A, "A-WEB", "A-IP01", "RETE"),       (CF_A, "A-WEB", "A-DOM01", "RETE"),
    (CF_A, "A-MAIL", "A-DOM01", "RETE"),     (CF_A, "A-OLD", "A-NET01", "RETE"),
    (CF_B, "B-VIRT", "B-DCMI", "HOSTING"),   (CF_B, "B-VIRT", "B-NET", "RETE"),
    (CF_B, "B-VIRT", "B-REPL", "BACKUP"),    (CF_B, "B-VIRT", "B-IP", "RETE"),
    (CF_B, "B-REPL", "B-DCRM", "HOSTING"),   (CF_B, "B-PORT", "B-VIRT", "HOSTING"),
    (CF_B, "B-PORT", "B-DBCLI", "DATI"),     (CF_B, "B-PORT", "B-DOM", "RETE"),
    (CF_B, "B-DBCLI", "B-VIRT", "HOSTING"),  (CF_B, "B-NOC", "B-NET", "RETE"),
    (CF_B, "B-NET", "B-DCMI", "HOSTING"),
    (CF_C, "C-MES", "C-NET", "RETE"),        (CF_C, "C-MES", "C-ERP", "APPLICATIVA"),
    (CF_C, "C-CNC", "C-MES", "APPLICATIVA"), (CF_C, "C-NAS", "C-NET", "RETE"),
]

# (org, codice, denominazione, descrizione, macro_area, categoria, motivazione, ambito, perimetro,
#  responsabile, rto, rpo, [(asset, tipo_supporto)])
SERVIZI = [
    (CF_A, "A-S01", "Potabilizzazione e distribuzione di acqua potabile",
     "Captazione, trattamento e distribuzione dell'acqua potabile agli utenti del territorio servito",
     "MA02", "ALTO", "Servizio NIS primario: un'interruzione incide sulla salute pubblica. Valutazione d'impatto BIA-2026-01 del 15/04/2026",
     "ESTERNO", False, "A_OT", 4, 1, [("A-SCADA", "PRIMARIO"), ("A-PLC01", "PRIMARIO"), ("A-NET01", "PRIMARIO"), ("A-HIST", "SECONDARIO")]),
    (CF_A, "A-S02", "Telecontrollo della rete idrica", "Monitoraggio continuo di pressioni, portate e livelli dei serbatoi",
     "MA01", "ALTO", None, "INTERNO", False, "A_OT", 2, 1, [("A-SCADA", "PRIMARIO"), ("A-NET01", "PRIMARIO"), ("A-HIST", "SECONDARIO")]),
    (CF_A, "A-S03", "Raccolta e depurazione delle acque reflue", "Gestione degli impianti di depurazione e della rete fognaria",
     "MA02", "MEDIO", None, "ESTERNO", False, "A_OT", 12, 4, [("A-NET01", "PRIMARIO"), ("A-SCADA", "SECONDARIO")]),
    (CF_A, "A-S04", "Gestione utenze, letture e fatturazione", "Contratti di fornitura, letture dei contatori, fatturazione e incassi",
     "MA05", "MEDIO", "Dati personali di oltre 150.000 utenze e fatturazione regolata: valutazione BIA-2026-02 del 15/04/2026",
     "ESTERNO", False, "A_COMM", 48, 24, [("A-CRM", "PRIMARIO"), ("A-DBUT", "PRIMARIO")]),
    (CF_A, "A-S05", "Sportello clienti online", "Pratiche, pagamenti e segnalazioni tramite portale web",
     "MA05", "BASSO", None, "ESTERNO", False, "A_COMM", 72, 24, [("A-WEB", "PRIMARIO"), ("A-CRM", "SECONDARIO")]),
    (CF_A, "A-S06", "Amministrazione del personale e paghe", "Gestione giuridica ed economica del personale",
     "MA06", "BASSO", None, "INTERNO", False, "A_HR", None, None, []),
    (CF_A, "A-S07", "Magazzino ricambi e logistica", "Gestione dei ricambi per gli impianti e delle movimentazioni",
     "MA07", "BASSO", None, "INTERNO", False, "A_PDC", None, None, [("A-SRV01", "SECONDARIO")]),
    (CF_A, "A-S08", "Controllo dell'impianto strategico di adduzione", "Servizio incluso nel Perimetro di sicurezza nazionale cibernetica",
     "MA01", "ALTO", None, "INTERNO", True, "A_OT", 1, 0, [("A-SCADA", "PRIMARIO")]),
    (CF_A, "A-S09", "Comunicazione istituzionale e avvisi agli utenti", "Sito istituzionale, avvisi di interruzione e comunicazioni",
     "MA08", "MINIMO", None, "ESTERNO", False, "A_COMM", None, None, [("A-MAIL", "PRIMARIO"), ("A-WEB", "SECONDARIO")]),
    (CF_A, "A-S10", "Monitoraggio della sicurezza informatica", "Rilevazione e gestione degli eventi di sicurezza tramite SOC",
     "MA01", "ALTO", None, "INTERNO", False, "A_CISO", 4, 1, [("A-SIEM", "PRIMARIO"), ("A-AD", "SECONDARIO")]),
    (CF_B, "B-S01", "Colocation e housing", "Ospitalità di apparati dei clienti nei data center",
     "MA02", "ALTO", "Servizio erogato a soggetti essenziali; SLA di disponibilità 99,98%: valutazione BIA-2026-05 del 20/04/2026",
     "ESTERNO", False, "B_OPS", 1, 0, [("B-DCMI", "PRIMARIO"), ("B-NET", "PRIMARIO")]),
    (CF_B, "B-S02", "Cloud IaaS per clienti", "Macchine virtuali, storage e reti virtuali in modalità self-service",
     "MA02", "MEDIO", None, "ESTERNO", False, "B_OPS", 8, 1, [("B-VIRT", "PRIMARIO"), ("B-NET", "PRIMARIO"), ("B-REPL", "SECONDARIO")]),
    (CF_B, "B-S03", "NOC e monitoraggio dell'infrastruttura", "Presidio H24 di impianti, rete e piattaforme",
     "MA01", "ALTO", None, "INTERNO", False, "B_OPS", 1, 0, [("B-NOC", "PRIMARIO")]),
    (CF_B, "B-S04", "Gestione clienti e provisioning", "Contratti, ordini, attivazioni e assistenza ai clienti",
     "MA05", "BASSO", None, "ESTERNO", False, "B_COMM", 24, 4, [("B-PORT", "PRIMARIO"), ("B-DBCLI", "PRIMARIO")]),
    (CF_B, "B-S05", "Logistica apparati e magazzino", "Gestione dei ricambi e delle spedizioni di apparati",
     "MA07", "BASSO", "Ricambi critici per rispettare i tempi di ripristino contrattuali: valutazione BIA-2026-06 del 20/04/2026",
     "INTERNO", False, "B_OPS", None, None, []),
    (CF_B, "B-S06", "Amministrazione del personale", "Paghe, presenze e adempimenti del personale",
     "MA06", "BASSO", None, "INTERNO", False, "B_RL", None, None, [("B-HR", "PRIMARIO")]),
    (CF_C, "C-S01", "Produzione di componenti meccanici", "Lavorazioni meccaniche di precisione su commessa",
     "MA02", "MEDIO", None, "ESTERNO", False, "C_PROD", 24, 8, [("C-CNC", "PRIMARIO"), ("C-MES", "PRIMARIO")]),
    (CF_C, "C-S02", "Progettazione CAD/CAM", "Progettazione e programmazione delle lavorazioni",
     "MA03", "MEDIO", None, "INTERNO", False, "C_PROD", 48, 24, [("C-NAS", "PRIMARIO")]),
    (CF_C, "C-S03", "Gestione ordini e clienti", "Offerte, ordini, fatturazione ai clienti",
     "MA05", "BASSO", None, "ESTERNO", False, "C_UFF", 48, 24, [("C-ERP", "PRIMARIO")]),
    (CF_C, "C-S04", "Spedizioni e logistica", "Pianificazione e tracciamento delle spedizioni",
     "MA07", "BASSO", None, "ESTERNO", False, "C_UFF", None, None, [("C-ERP", "SECONDARIO")]),
]

# (org, codice, fornitore, oggetto, tipo, criticità, inizio, fine, clausole, localizzazione,
#  referente fornitore, referente interno, [(asset, ruolo_fornitore)])
CONTRATTI = [
    (CF_A, "A-C01", "NIMBUS", "Replica di disaster recovery in cloud", "CLOUD_IAAS", 3, "2023-01-01", None, True, "LU", "F_NIMBUS", "A_PDC", [("A-BKP", "HOSTING")]),
    (CF_A, "A-C02", "TELERETE", "Rete MPLS di telecontrollo e accesso Internet", "CONNETTIVITA", 4, "2021-07-01", "2027-06-30", True, "IT", "F_TELE", "A_OT", [("A-NET01", "EROGAZIONE")]),
    (CF_A, "A-C03", "SECUROPS", "Servizio SOC gestito H24", "MSSP", 3, "2024-03-01", None, True, "IT", "F_SECUR", "A_CISO", [("A-SIEM", "GESTIONE")]),
    (CF_A, "A-C04", "AQUASOFT", "Manutenzione correttiva ed evolutiva della piattaforma SCADA", "SVILUPPO_SW", 4, "2020-06-01", None, False, "IT", "F_AQUA", "A_OT", [("A-SCADA", "MANUTENZIONE"), ("A-HIST", "SVILUPPO")]),
    (CF_A, "A-C05", "ATLANTIC", "Piattaforma CRM e fatturazione in SaaS", "CLOUD_SAAS", 3, "2022-01-10", "2026-12-31", True, "US", "F_ATL", "A_COMM", [("A-CRM", "EROGAZIONE")]),
    (CF_A, "A-C06", "ELETTRO", "Manutenzione UPS e gruppi elettrogeni", "MANUT_HW", 3, "2023-04-01", None, False, None, "F_ELETT", "A_PDC", [("A-UPS01", "MANUTENZIONE")]),
    (CF_A, "A-C07", "INDAUTO", "Assistenza tecnica PLC di potabilizzazione", "MANUT_HW", 3, "2021-01-01", "2025-12-31", True, "DE", "F_INDAUTO", "A_OT", [("A-PLC01", "MANUTENZIONE")]),
    (CF_B, "B-C01", "TELERETE", "Transito IP e fibre metropolitane", "CONNETTIVITA", 4, "2020-01-01", None, True, "IT", "F_TELE", "B_OPS", [("B-NET", "EROGAZIONE")]),
    (CF_B, "B-C02", "SECUROPS", "SOC e gestione degli incidenti", "MSSP", 3, "2023-06-01", None, True, "IT", "F_SECUR", "B_CISO", [("B-NOC", "GESTIONE")]),
    (CF_B, "B-C03", "ELETTRO", "Manutenzione degli impianti elettrici dei data center", "MANUT_HW", 3, "2022-01-01", None, True, None, "F_ELETT", "B_OPS", [("B-DCMI", "MANUTENZIONE"), ("B-DCRM", "MANUTENZIONE")]),
    (CF_B, "B-C04", "NIMBUS", "Gestionale paghe in SaaS", "CLOUD_SAAS", 2, "2021-01-01", None, True, "LU", "F_NIMBUS", "B_RL", [("B-HR", "EROGAZIONE")]),
    (CF_C, "C-C01", "CLOUDNOVA", "Hosting dell'ERP gestionale", "HOSTING", 3, "2024-01-01", None, True, "IT", "B_COMM", "C_PDC", [("C-ERP", "HOSTING")]),
    (CF_C, "C-C02", "INDAUTO", "Assistenza sui centri di lavoro CNC", "MANUT_HW", 3, "2023-05-01", None, False, "DE", "F_INDAUTO", "C_PROD", [("C-CNC", "MANUTENZIONE")]),
]

# Modifiche successive al caricamento: alimentano versioning e storico
AGGIORNAMENTI = [
    ("asset", CF_A, "A-SCADA", "descrizione",
     "Supervisione e comando degli impianti di captazione, potabilizzazione, distribuzione e dei serbatoi"),
    ("servizio", CF_B, "B-S02", "rto_ore", 4),
]
# Profilo 2025 dell'Acquedotto già inviato ad ACN (snapshot storico)
PROFILO_STORICO = dict(org=CF_A, tipo="PROFILO_COMPLETO", anno=2025, data=D1,
                       note="Profilo trasmesso con l'aggiornamento annuale 2025", protocollo="ACN-NIS-2025-000417")


# =============================================================================
# VALIDAZIONE (stesse regole dello schema)
# =============================================================================
class ErroreDati(Exception):
    pass


def verifica(cond: bool, msg: str) -> None:
    if not cond:
        raise ErroreDati(msg)


def asset_key(cf, cod):
    return (cf, cod)


def valida() -> None:
    cfs = {o["cf"] for o in ORGANIZZAZIONI}
    for o in ORGANIZZAZIONI:
        verifica(re.fullmatch(r"[0-9]{11}", o["cf"]) is not None, f"CF organizzazione {o['cf']}")
        verifica(re.fullmatch(r"[0-9]{5}", o["cap"]) is not None, "CAP")
        verifica(re.fullmatch(r"[A-Z]{2}", o["provincia"]) is not None, "provincia")
        verifica(RE_EMAIL.match(o["pec"]) and RE_EMAIL.match(o["email"]), "email organizzazione")
        verifica(RE_TEL.match(o["telefono"]) is not None, "telefono organizzazione")
        verifica(sum(1 for s in o["settori"] if s[2]) <= 1, "più settori principali")
        for s, ss, _ in o["settori"]:
            verifica(s in SETTORE_MODELLO, f"settore {s}")
            verifica(ss is None or SOTTOSETTORE_SETTORE.get(ss) == s, f"sottosettore {ss} non di {s}")
    emails = [p["email"].lower() for p in P.values()]
    verifica(len(emails) == len(set(emails)), "email persona duplicata")
    cfp = [p["cf"] for p in P.values() if p["cf"]]
    verifica(len(cfp) == len(set(cfp)), "CF persona duplicato")
    for k, p in P.items():
        verifica(RE_EMAIL.match(p["email"]) is not None, f"email {k}")
        verifica(p["telefono"] is None or RE_TEL.match(p["telefono"]) is not None, f"telefono {k}")
        verifica(p["cf"] is None or RE_CF_PERSONA.match(p["cf"]) is not None, f"CF {k}: {p['cf']}")

    # Incarichi (stato finale): vincoli di esclusione
    finali = incarichi_finali()
    for i, a in enumerate(finali):
        verifica(a[0] in cfs and a[1] in P and a[2] in RUOLI, f"incarico {a}")
        for b in finali[i + 1:]:
            if a[0] != b[0] or not sovrapposti(a[3], a[4], b[3], b[4]):
                continue
            verifica(not (a[2] == b[2] and a[2] in ("RAPPR_LEGALE", "PDC", "SPDC")), f"ruolo unico violato {a} {b}")
            verifica(not (a[1] == b[1] and {a[2], b[2]} <= {"PDC", "SPDC"}), f"PDC=SPDC {a} {b}")
            verifica(not (a[1] == b[1] and a[2] == b[2]), f"incarico duplicato {a} {b}")

    org_asset = {}
    for a in ASSET:
        cf, cod, _, _, tipo, r, i, d, resp, _, _, stato, att, dism = a
        verifica(asset_key(cf, cod) not in org_asset, f"asset duplicato {cod}")
        org_asset[asset_key(cf, cod)] = a
        verifica(tipo in TIPI_ASSET, f"tipo asset {tipo}")
        verifica(all(1 <= x <= 4 for x in (r, i, d)), f"livelli {cod}")
        verifica(max(r, i, d) < 3 or resp is not None, f"asset {cod} critico senza responsabile")
        verifica(resp is None or resp in P, f"responsabile {resp}")
        verifica(stato != "DISMESSO" or dism is not None, f"{cod} dismesso senza data")
        verifica(dism is None or att is None or dism >= att, f"date {cod}")

    for cf, a1, a2, tipo in DIPENDENZE:
        verifica(asset_key(cf, a1) in org_asset and asset_key(cf, a2) in org_asset, f"dipendenza {a1}->{a2}")
        verifica(a1 != a2, "autodipendenza")
    # DAG
    adiacenza = defaultdict(list)
    for cf, a1, a2, _ in DIPENDENZE:
        adiacenza[(cf, a1)].append((cf, a2))
    stato_visita = {}

    def dfs(n):
        stato_visita[n] = 1
        for m in adiacenza[n]:
            verifica(stato_visita.get(m) != 1, f"ciclo nel grafo attraverso {m}")
            if m not in stato_visita:
                dfs(m)
        stato_visita[n] = 2
    for n in list(adiacenza):
        if n not in stato_visita:
            dfs(n)

    modello = {o["cf"]: modello_org(o) for o in ORGANIZZAZIONI}
    for s in SERVIZI:
        cf, cod, _, descr, ma, cat, motiv, ambito, perim, resp, rto, rpo, supporti = s
        verifica(descr, f"descrizione {cod}")
        verifica(not perim or cat == "ALTO", f"{cod}: perimetro con categoria non ALTO")
        pred = PREDEFINITA[(ma, modello[cf])]
        verifica(perim or cat == pred or (motiv and motiv.strip()), f"{cod}: scostamento {pred}->{cat} senza motivazione")
        verifica(resp in P, f"responsabile {resp}")
        for a, t in supporti:
            verifica(asset_key(cf, a) in org_asset, f"{cod}: asset {a} di altra organizzazione o inesistente")
            verifica(t in ("PRIMARIO", "SECONDARIO"), "tipo supporto")

    for c in CONTRATTI:
        cf, cod, forn, _, tipo, crit, ini, fine, _, loc, ref_f, ref_i, assets = c
        verifica(forn in FORNITORI and tipo in TIPI_FORNITURA and 1 <= crit <= 4, f"contratto {cod}")
        verifica(fine is None or fine >= ini, f"periodo {cod}")
        verifica(loc is None or re.fullmatch(r"[A-Z]{2}", loc) is not None, f"localizzazione {cod}")
        verifica(ref_f in P and (ref_i is None or ref_i in P), f"referenti {cod}")
        for a, _ in assets:
            verifica(asset_key(cf, a) in org_asset, f"{cod}: asset {a} di altra organizzazione o inesistente")


def sovrapposti(i1, f1, i2, f2) -> bool:
    return i1 <= (f2 or "9999-12-31") and i2 <= (f1 or "9999-12-31")


def incarichi_finali():
    risultato = []
    for inc in INCARICHI:
        cf, pk, ruolo, ini, fine, atto = inc
        if cf == CAMBIO_PDC["org"] and pk == CAMBIO_PDC["uscente"] and ruolo == "PDC":
            fine = CAMBIO_PDC["fine"]
        risultato.append((cf, pk, ruolo, ini, fine, atto))
    risultato.append((CAMBIO_PDC["org"], CAMBIO_PDC["entrante"], "PDC", CAMBIO_PDC["inizio"], None, CAMBIO_PDC["atto"]))
    return risultato


def modello_org(o) -> str:
    principali = [s for s in o["settori"] if s[2]]
    if principali:
        return SETTORE_MODELLO[principali[0][0]]
    if o["settori"]:
        return min(SETTORE_MODELLO[s[0]] for s in o["settori"])
    return "ALL2"


# =============================================================================
# CALCOLO INDIPENDENTE DEI RISULTATI ATTESI
# =============================================================================
def in_esercizio(a, rif) -> bool:
    att, dism = a[12], a[13]
    return (att is None or att <= rif) and (dism is None or dism > rif)


def contratto_in_vigore(c, rif) -> bool:
    return c[6] <= rif and (c[7] is None or c[7] >= rif)


def criticita(cf, rif):
    """Restituisce {codice: (effettiva, dichiarata, da_servizi, origine)} per gli asset in esercizio."""
    attivi = {a[1]: a for a in ASSET if a[0] == cf and in_esercizio(a, rif)}
    base, dich, dasrv = {}, {}, {}
    for cod, a in attivi.items():
        dich[cod] = max(a[5], a[6], a[7])
        valori = []
        for s in SERVIZI:
            if s[0] != cf:
                continue
            for acod, tipo in s[12]:
                if acod == cod:
                    liv = LIVELLO_CATEGORIA[s[5]]
                    valori.append(liv if tipo == "PRIMARIO" else liv - 1)
        dasrv[cod] = max(valori) if valori else None
        base[cod] = max(dich[cod], dasrv[cod] if dasrv[cod] is not None else 0)
    succ = defaultdict(list)
    for dcf, a1, a2, _ in DIPENDENZE:
        if dcf == cf:
            succ[a1].append(a2)
    effettiva = {cod: base[cod] for cod in attivi}
    for origine in attivi:                      # visita da ogni asset lungo nodi in esercizio
        visti, pila = {origine}, [origine]
        while pila:
            n = pila.pop()
            for m in succ[n]:
                if m in attivi and m not in visti:
                    visti.add(m)
                    pila.append(m)
                    effettiva[m] = max(effettiva[m], base[origine])
    risultato = {}
    for cod in attivi:
        eff = max(effettiva[cod], 1)
        if effettiva[cod] <= dich[cod]:
            orig = "DICHIARATA"
        elif effettiva[cod] <= (dasrv[cod] or 0):
            orig = "SERVIZI"
        else:
            orig = "DIPENDENZE"
        risultato[cod] = (eff, dich[cod], dasrv[cod], orig)
    return risultato


def punti_contatto(cf, rif):
    return [i for i in incarichi_finali() if i[0] == cf and i[3] <= rif and (i[4] is None or i[4] >= rif)]


def controlli(cf, rif):
    esiti = []
    pc = punti_contatto(cf, rif)
    for r in RUOLI_OBBLIGATORI:
        if not any(i[2] == r for i in pc):
            esiti.append(("BLOCCANTE", "QC01", f"ruolo:{r}"))
    org = next(o for o in ORGANIZZAZIONI if o["cf"] == cf)
    if not any(s[2] for s in org["settori"]):
        esiti.append(("BLOCCANTE", "QC02", f"organizzazione:{cf}"))
    crit = criticita(cf, rif)
    responsabili = {a[1]: a[8] for a in ASSET if a[0] == cf}
    for cod, (eff, *_r) in crit.items():
        if eff >= 3 and responsabili[cod] is None:
            esiti.append(("AVVISO", "QC04", f"asset:{cod}"))
    for c in CONTRATTI:
        if c[0] != cf:
            continue
        if contratto_in_vigore(c, rif):
            if c[5] >= 3 and not c[8]:
                esiti.append(("AVVISO", "QC05", f"contratto:{c[1]}"))
            if c[9] is not None and c[9] not in PAESI_SEE:
                esiti.append(("AVVISO", "QC06", f"contratto:{c[1]}"))
        if c[7] is not None and c[7] < rif:
            asset_attivi = [a for a in ASSET if a[0] == cf and in_esercizio(a, rif)]
            if any(a[1] == x for x, _ in c[12] for a in asset_attivi):
                esiti.append(("AVVISO", "QC08", f"contratto:{c[1]}"))
    for s in SERVIZI:
        if s[0] == cf and not s[12]:
            esiti.append(("AVVISO", "QC07", f"servizio:{s[1]}"))
    # QC09: l'oggetto contiene l'id dell'incarico (non noto in Python): si confronta solo il codice
    for i in pc:
        if i[2] in ("PDC", "SPDC") and P[i[1]]["cf"] is None:
            esiti.append(("AVVISO", "QC09", "incarico"))
    return esiti


def risorse_internet(cf, rif):
    return [a for a in ASSET if a[0] == cf and a[4] in ("IP_PUBBLICO", "DOMINIO") and in_esercizio(a, rif)]


def servizi_elenco(cf):
    return [s for s in SERVIZI if s[0] == cf and not s[8]]


def valori_attesi():
    attesi = []
    for o in ORGANIZZAZIONI:
        cf = o["cf"]
        for rif in (D1, D2):
            crit = criticita(cf, rif)
            critici = sorted(c for c, v in crit.items() if v[0] >= 3)
            attesi.append((cf, rif, "asset_critici", ",".join(critici)))
            attesi.append((cf, rif, "origine_criticita", ",".join(f"{c}:{crit[c][3]}" for c in critici)))
            attesi.append((cf, rif, "servizi_elenco", ",".join(sorted(s[1] for s in servizi_elenco(cf)))))
            contratti = sorted(c[1] for c in CONTRATTI if c[0] == cf and contratto_in_vigore(c, rif))
            attesi.append((cf, rif, "contratti_in_vigore", ",".join(contratti)))
            pc = punti_contatto(cf, rif)
            attesi.append((cf, rif, "punti_contatto",
                           ",".join(sorted(f"{i[2]}:{P[i[1]]['cognome']}" for i in pc))))
            qc = controlli(cf, rif)
            attesi.append((cf, rif, "controlli",
                           ",".join(sorted(f"{g}:{c}:{ogg}" for g, c, ogg in qc))))
            ri = risorse_internet(cf, rif)
            attesi.append((cf, rif, "risorse_internet", ",".join(sorted(a[1] for a in ri))))
            righe = 1 + len(pc) + len(ri) + len(servizi_elenco(cf)) + len(critici) + len(contratti)
            attesi.append((cf, rif, "righe_profilo", str(righe)))
    return attesi


# =============================================================================
# EMISSIONE SQL
# =============================================================================
def q(v) -> str:
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    return "'" + str(v).replace("'", "''") + "'"


def pers(k):
    return "NULL" if k is None else f"pg_temp.persona({q(P[k]['email'])})"


def genera_seed() -> str:
    L = []
    w = L.append
    w("-- =============================================================================")
    w("-- Registro NIS2 / ACN - 06_dati_test.sql")
    w("-- Dataset SIMULATO generato da tools/genera_dati_test.py: NON modificare a mano.")
    w("-- Tre organizzazioni fittizie:")
    w(f"--   {CF_A}  Acquedotto Sabino Servizi Idrici S.p.A.  (acqua potabile, modello ALL1, essenziale)")
    w(f"--   {CF_B}  CloudNova Data Center S.p.A.             (infrastrutture digitali, ALL2, essenziale)")
    w(f"--   {CF_C}  Meccanica Tirrena S.r.l.                 (fabbricazione, ALL1, importante)")
    w("-- Identificativi con carattere di controllo volutamente errato, domini .example (RFC 2606),")
    w("-- indirizzi IP dei blocchi di documentazione (RFC 5737).")
    w("-- =============================================================================")
    w("")
    w("BEGIN;")
    w("SELECT set_config('nis2.utente', 'caricamento_dati_test', true);")
    w("")
    w("-- Funzioni di appoggio temporanee (solo per questa sessione): risolvono le chiavi")
    w("-- naturali negli identificativi surrogati, rendendo lo script leggibile e indipendente")
    w("-- dai valori generati dalle colonne IDENTITY.")
    w("CREATE FUNCTION pg_temp.org(p_cf text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT id FROM nis2.organizzazione WHERE codice_fiscale = p_cf $$;")
    w("CREATE FUNCTION pg_temp.persona(p_email text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT id FROM nis2.persona WHERE lower(email) = lower(p_email) $$;")
    w("CREATE FUNCTION pg_temp.asset(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT a.id FROM nis2.asset a JOIN nis2.organizzazione o ON o.id = a.organizzazione_id")
    w("   WHERE o.codice_fiscale = p_cf AND a.codice = p_codice $$;")
    w("CREATE FUNCTION pg_temp.servizio(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT s.id FROM nis2.servizio s JOIN nis2.organizzazione o ON o.id = s.organizzazione_id")
    w("   WHERE o.codice_fiscale = p_cf AND s.codice = p_codice $$;")
    w("CREATE FUNCTION pg_temp.contratto(p_cf text, p_codice text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT c.id FROM nis2.contratto_fornitura c JOIN nis2.organizzazione o ON o.id = c.organizzazione_id")
    w("   WHERE o.codice_fiscale = p_cf AND c.codice = p_codice $$;")
    w("CREATE FUNCTION pg_temp.fornitore(p_paese text, p_idf text) RETURNS bigint LANGUAGE sql STABLE AS")
    w("$$ SELECT id FROM nis2.fornitore WHERE paese = p_paese AND identificativo_fiscale = p_idf $$;")
    w("")

    w("-- Organizzazioni -----------------------------------------------------------------")
    w("INSERT INTO nis2.organizzazione (codice_fiscale, partita_iva, denominazione, tipo_soggetto, dimensione,")
    w("    indirizzo_sede_legale, cap, comune, provincia, domicilio_digitale, email, telefono, data_inclusione_elenco) VALUES")
    righe = []
    for o in ORGANIZZAZIONI:
        righe.append(f"({q(o['cf'])}, {q(o['cf'])}, {q(o['denominazione'])}, {q(o['tipo'])}, {q(o['dimensione'])},\n"
                     f"    {q(o['indirizzo'])}, {q(o['cap'])}, {q(o['comune'])}, {q(o['provincia'])}, "
                     f"{q(o['pec'])}, {q(o['email'])}, {q(o['telefono'])}, {q(o['inclusione'])})")
    w(",\n".join(righe) + ";")
    w("")
    w("INSERT INTO nis2.organizzazione_settore (organizzazione_id, settore_codice, sottosettore_codice, principale) VALUES")
    righe = []
    for o in ORGANIZZAZIONI:
        for s, ss, pr in o["settori"]:
            righe.append(f"(pg_temp.org({q(o['cf'])}), {q(s)}, {q(ss)}, {q(pr)})")
    w(",\n".join(righe) + ";")
    w("")

    w("-- Persone (interni e referenti dei fornitori) ----------------------------------------")
    w("INSERT INTO nis2.persona (nome, cognome, codice_fiscale, email, telefono, qualifica) VALUES")
    righe = [f"({q(p['nome'])}, {q(p['cognome'])}, {q(p['cf'])}, {q(p['email'])}, {q(p['telefono'])}, {q(p['qualifica'])})"
             for p in P.values()]
    w(",\n".join(righe) + ";")
    w("")

    w("-- Incarichi ------------------------------------------------------------------------")
    w("INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio, data_fine, atto_nomina) VALUES")
    righe = [f"(pg_temp.org({q(cf)}), {pers(pk)}, {q(r)}, {q(ini)}, {q(fine)}, {q(atto)})"
             for cf, pk, r, ini, fine, atto in INCARICHI]
    w(",\n".join(righe) + ";")
    w("")
    w("-- Avvicendamento del punto di contatto: chiusura dell'incarico uscente (UPDATE -> nuova")
    w("-- versione e riga di storico) e designazione del nuovo punto di contatto.")
    w(f"UPDATE nis2.incarico SET data_fine = {q(CAMBIO_PDC['fine'])}")
    w(f" WHERE organizzazione_id = pg_temp.org({q(CAMBIO_PDC['org'])})")
    w(f"   AND persona_id = {pers(CAMBIO_PDC['uscente'])} AND ruolo_codice = 'PDC';")
    w("INSERT INTO nis2.incarico (organizzazione_id, persona_id, ruolo_codice, data_inizio, data_fine, atto_nomina) VALUES")
    w(f"(pg_temp.org({q(CAMBIO_PDC['org'])}), {pers(CAMBIO_PDC['entrante'])}, 'PDC', {q(CAMBIO_PDC['inizio'])}, NULL, {q(CAMBIO_PDC['atto'])});")
    w("")

    w("-- Asset ----------------------------------------------------------------------------")
    w("INSERT INTO nis2.asset (organizzazione_id, codice, denominazione, descrizione, tipo_asset_codice,")
    w("    riservatezza, integrita, disponibilita, responsabile_id, identificativo_tecnico, ubicazione,")
    w("    stato, data_attivazione, data_dismissione) VALUES")
    righe = []
    for cf, cod, den, descr, tipo, r, i, d, resp, ident, ubic, stato, att, dism in ASSET:
        righe.append(f"(pg_temp.org({q(cf)}), {q(cod)}, {q(den)}, {q(descr)}, {q(tipo)},\n"
                     f"    {r}, {i}, {d}, {pers(resp)}, {q(ident)}, {q(ubic)}, {q(stato)}, {q(att)}, {q(dism)})")
    w(",\n".join(righe) + ";")
    w("")
    w("-- Dipendenze tra asset (grafo aciclico) ------------------------------------------------")
    w("INSERT INTO nis2.dipendenza_asset (asset_id, asset_richiesto_id, tipo_dipendenza) VALUES")
    righe = [f"(pg_temp.asset({q(cf)}, {q(a1)}), pg_temp.asset({q(cf)}, {q(a2)}), {q(t)})" for cf, a1, a2, t in DIPENDENZE]
    w(",\n".join(righe) + ";")
    w("")

    w("-- Servizi (la categoria diversa dalla pre-assegnata richiede la motivazione) ------------")
    w("INSERT INTO nis2.servizio (organizzazione_id, codice, denominazione, descrizione, macro_area_codice,")
    w("    categoria_codice, motivazione_scostamento, ambito, soggetto_perimetro, responsabile_id, rto_ore, rpo_ore) VALUES")
    righe = []
    for cf, cod, den, descr, ma, cat, motiv, amb, perim, resp, rto, rpo, _ in SERVIZI:
        righe.append(f"(pg_temp.org({q(cf)}), {q(cod)}, {q(den)},\n    {q(descr)},\n"
                     f"    {q(ma)}, {q(cat)}, {q(motiv)}, {q(amb)}, {q(perim)}, {pers(resp)}, {q(rto)}, {q(rpo)})")
    w(",\n".join(righe) + ";")
    w("")
    w("INSERT INTO nis2.servizio_asset (servizio_id, asset_id, tipo_supporto) VALUES")
    righe = []
    for s in SERVIZI:
        for a, t in s[12]:
            righe.append(f"(pg_temp.servizio({q(s[0])}, {q(s[1])}), pg_temp.asset({q(s[0])}, {q(a)}), {q(t)})")
    w(",\n".join(righe) + ";")
    w("")

    w("-- Fornitori e contratti ----------------------------------------------------------------")
    w("INSERT INTO nis2.fornitore (denominazione, identificativo_fiscale, paese, sito_web, certificazione_iso27001) VALUES")
    righe = [f"({q(f['denominazione'])}, {q(f['idf'])}, {q(f['paese'])}, {q(f['sito'])}, {q(f['iso'])})" for f in FORNITORI.values()]
    w(",\n".join(righe) + ";")
    w("")
    w("INSERT INTO nis2.contratto_fornitura (organizzazione_id, fornitore_id, codice, oggetto, tipo_fornitura_codice,")
    w("    criticita, data_inizio, data_fine, clausole_sicurezza, localizzazione_dati,")
    w("    referente_fornitore_id, referente_interno_id) VALUES")
    righe = []
    for cf, cod, forn, ogg, tipo, crit, ini, fine, cl, loc, rf, ri, _ in CONTRATTI:
        f = FORNITORI[forn]
        righe.append(f"(pg_temp.org({q(cf)}), pg_temp.fornitore({q(f['paese'])}, {q(f['idf'])}), {q(cod)}, {q(ogg)}, {q(tipo)},\n"
                     f"    {crit}, {q(ini)}, {q(fine)}, {q(cl)}, {q(loc)}, {pers(rf)}, {pers(ri)})")
    w(",\n".join(righe) + ";")
    w("")
    w("INSERT INTO nis2.asset_fornitura (asset_id, contratto_id, ruolo_fornitore) VALUES")
    righe = []
    for c in CONTRATTI:
        for a, ruolo in c[12]:
            righe.append(f"(pg_temp.asset({q(c[0])}, {q(a)}), pg_temp.contratto({q(c[0])}, {q(c[1])}), {q(ruolo)})")
    w(",\n".join(righe) + ";")
    w("")

    w("-- Modifiche successive (versioning e storico) --------------------------------------------")
    for tab, cf, cod, campo, valore in AGGIORNAMENTI:
        fn = "asset" if tab == "asset" else "servizio"
        w(f"UPDATE nis2.{tab} SET {campo} = {q(valore)} WHERE id = pg_temp.{fn}({q(cf)}, {q(cod)});")
    w("")

    ps = PROFILO_STORICO
    w("-- Profilo 2025 dell'Acquedotto: generato alla data del 30/06/2025, validato e registrato")
    w("-- come inviato (snapshot immutabile con impronta SHA-256).")
    w(f"SELECT set_config('nis2.data_riferimento', {q(ps['data'])}, true);")
    w("DO $$")
    w("DECLARE")
    w("    v_id bigint;")
    w("BEGIN")
    w(f"    v_id := nis2.fn_genera_profilo(pg_temp.org({q(ps['org'])}), {q(ps['tipo'])}, {ps['anno']}, {q(ps['note'])});")
    w("    PERFORM nis2.fn_valida_profilo(v_id);")
    w(f"    PERFORM nis2.fn_registra_invio(v_id, {q(ps['protocollo'])});")
    w("END;")
    w("$$;")
    w("SELECT set_config('nis2.data_riferimento', '', true);")
    w("")
    w("COMMIT;")
    w("")
    return "\n".join(L)


def genera_attesi() -> str:
    L = ["-- =============================================================================",
         "-- Registro NIS2 / ACN - test/01_valori_attesi.sql",
         "-- Generato da tools/genera_dati_test.py: risultati attesi calcolati in Python con",
         "-- un'implementazione indipendente della logica delle viste. NON modificare a mano.",
         "-- Liste ordinate per codice (collation \"C\"), separate da virgola.",
         "-- =============================================================================",
         "CREATE TABLE nis2_test.atteso (",
         "    organizzazione_cf text NOT NULL,",
         "    data_rif          date NOT NULL,",
         "    metrica           text NOT NULL,",
         "    valore            text NOT NULL,",
         "    PRIMARY KEY (organizzazione_cf, data_rif, metrica)",
         ");",
         "INSERT INTO nis2_test.atteso (organizzazione_cf, data_rif, metrica, valore) VALUES"]
    righe = [f"({q(cf)}, {q(rif)}, {q(m)}, {q(v)})" for cf, rif, m, v in valori_attesi()]
    L.append(",\n".join(righe) + ";")
    L.append("")
    L.append("-- Valori di riferimento usati dai test sui profili")
    L.append("CREATE TABLE nis2_test.parametro (chiave text PRIMARY KEY, valore text NOT NULL);")
    L.append("INSERT INTO nis2_test.parametro (chiave, valore) VALUES")
    L.append(",\n".join([
        f"('cf_acquedotto', {q(CF_A)})",
        f"('cf_cloudnova', {q(CF_B)})",
        f"('cf_meccanica', {q(CF_C)})",
        f"('protocollo_2025', {q(PROFILO_STORICO['protocollo'])})",
    ]) + ";")
    L.append("")
    return "\n".join(L)


def main() -> None:
    valida()
    (RADICE / "sql" / "06_dati_test.sql").write_text(genera_seed(), encoding="utf-8")
    (RADICE / "sql" / "test").mkdir(parents=True, exist_ok=True)
    (RADICE / "sql" / "test" / "01_valori_attesi.sql").write_text(genera_attesi(), encoding="utf-8")
    print(f"Dataset valido: {len(ORGANIZZAZIONI)} organizzazioni, {len(P)} persone, {len(ASSET)} asset, "
          f"{len(DIPENDENZE)} dipendenze, {len(SERVIZI)} servizi, {len(CONTRATTI)} contratti")
    for cf, rif, m, v in valori_attesi():
        if m in ("asset_critici", "controlli", "righe_profilo"):
            print(f"  {cf} {rif} {m:15s} {v}")


if __name__ == "__main__":
    main()
