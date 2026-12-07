#!/usr/bin/env python3
"""
Registro NIS2 / ACN - genera_er_concettuale.py

Diagramma Entità-Relazione concettuale (notazione con cardinalità (min,max)):
  docs/img/er_concettuale.{dot,svg,png}

Le entità riportano l'identificatore (sottolineato) e gli attributi principali; le
associazioni sono rombi con i propri attributi; sui rami le cardinalità (min,max) di
partecipazione dell'entità. Le tipologie (tipo asset, tipo fornitura, livelli di
criticità) sono rese come attributi: nello schema logico diventano tabelle di dominio.

Uso:  python3 tools/genera_er_concettuale.py
"""
from __future__ import annotations

import re
import shutil
import subprocess
from pathlib import Path

IMG = Path(__file__).resolve().parent.parent / "docs" / "img"

# entità: nome -> (identificatore, [attributi], colore)
ENTITA = {
    "ORGANIZZAZIONE": ("codice_fiscale",
                       ["denominazione", "tipo_soggetto (essenziale/importante)", "dimensione",
                        "sede legale", "domicilio digitale", "stato"], "#BBDEFB"),
    "SETTORE": ("codice", ["denominazione", "allegato, numero"], "#ECEFF1"),
    "SOTTOSETTORE": ("codice", ["denominazione"], "#ECEFF1"),
    "MODELLO\nCATEGORIZZAZIONE": ("codice (ALL1/ALL2)", ["denominazione"], "#ECEFF1"),
    "MACRO_AREA": ("codice", ["denominazione", "ordine"], "#ECEFF1"),
    "CATEGORIA\nRILEVANZA": ("codice", ["denominazione", "livello (1-4)"], "#ECEFF1"),
    "PERSONA": ("id", ["nome, cognome", "codice_fiscale (0,1)", "email, pec, telefono", "qualifica"], "#BBDEFB"),
    "RUOLO": ("codice", ["denominazione", "obbligatorio"], "#ECEFF1"),
    "ASSET": ("organizzazione + codice",
              ["denominazione", "tipologia", "riservatezza, integrità,\ndisponibilità (1-4)",
               "identificativo tecnico", "ambiente, stato", "attivazione, dismissione",
               "/criticità effettiva (derivata)"], "#C8E6C9"),
    "SERVIZIO": ("organizzazione + codice",
                 ["denominazione, descrizione", "motivazione scostamento (0,1)", "ambito (interno/esterno)",
                  "soggetto al Perimetro", "RTO, RPO", "stato"], "#C8E6C9"),
    "FORNITORE": ("paese + identificativo fiscale", ["denominazione", "certificazione ISO/IEC 27001"], "#FFE0B2"),
    "CONTRATTO\nFORNITURA": ("organizzazione + codice",
                             ["oggetto", "tipologia di fornitura", "criticità (1-4)", "decorrenza, scadenza",
                              "clausole di sicurezza", "localizzazione dati"], "#FFE0B2"),
    "PROFILO_ACN": ("organizzazione + tipo +\nanno + versione",
                    ["data di riferimento", "stato (bozza/validato/inviato)", "contenuto CSV",
                     "impronta SHA-256", "protocollo ACN"], "#E1BEE7"),
}

# associazioni: nome -> ([(entità, cardinalità, ruolo)], [attributi])
ASSOCIAZIONI = {
    "OPERA_IN": ([("ORGANIZZAZIONE", "(1,N)", ""), ("SETTORE", "(0,N)", "")], ["principale", "sottosettore (0,1)"]),
    "ARTICOLATO_IN": ([("SETTORE", "(0,N)", ""), ("SOTTOSETTORE", "(1,1)", "")], []),
    "ADOTTA": ([("SETTORE", "(1,1)", ""), ("MODELLO\nCATEGORIZZAZIONE", "(0,N)", "")], []),
    "PREASSEGNA": ([("MACRO_AREA", "(1,N)", ""), ("MODELLO\nCATEGORIZZAZIONE", "(1,N)", ""),
                    ("CATEGORIA\nRILEVANZA", "(0,N)", "")], []),
    "INCARICO": ([("ORGANIZZAZIONE", "(1,N)", ""), ("PERSONA", "(0,N)", ""), ("RUOLO", "(0,N)", "")],
                 ["data inizio, data fine (0,1)", "atto di nomina"]),
    "POSSIEDE": ([("ORGANIZZAZIONE", "(0,N)", ""), ("ASSET", "(1,1)", "")], []),
    "EROGA": ([("ORGANIZZAZIONE", "(0,N)", ""), ("SERVIZIO", "(1,1)", "")], []),
    "SUPPORTA": ([("SERVIZIO", "(0,N)", ""), ("ASSET", "(0,N)", "")], ["tipo di supporto\n(primario/secondario)"]),
    "DIPENDE_DA": ([("ASSET", "(0,N)", "dipendente"), ("ASSET", "(0,N)", "richiesto")], ["tipo di dipendenza"]),
    "COLLOCATO_IN": ([("SERVIZIO", "(1,1)", ""), ("MACRO_AREA", "(0,N)", "")], []),
    "CATEGORIZZATO": ([("SERVIZIO", "(1,1)", ""), ("CATEGORIA\nRILEVANZA", "(0,N)", "")], []),
    "RESPONSABILE\nASSET": ([("PERSONA", "(0,N)", ""), ("ASSET", "(0,1)", "")], []),
    "RESPONSABILE\nSERVIZIO": ([("PERSONA", "(0,N)", ""), ("SERVIZIO", "(1,1)", "")], []),
    "STIPULA": ([("ORGANIZZAZIONE", "(0,N)", ""), ("CONTRATTO\nFORNITURA", "(1,1)", "")], []),
    "FORNISCE": ([("FORNITORE", "(0,N)", ""), ("CONTRATTO\nFORNITURA", "(1,1)", "")], []),
    "COPRE": ([("CONTRATTO\nFORNITURA", "(0,N)", ""), ("ASSET", "(0,N)", "")], ["ruolo del fornitore"]),
    "REFERENTE\nFORNITORE": ([("PERSONA", "(0,N)", ""), ("CONTRATTO\nFORNITURA", "(1,1)", "")], []),
    "REFERENTE\nINTERNO": ([("PERSONA", "(0,N)", ""), ("CONTRATTO\nFORNITURA", "(0,1)", "")], []),
    "GENERA": ([("ORGANIZZAZIONE", "(0,N)", ""), ("PROFILO_ACN", "(1,1)", "")], []),
}


def ident(nome: str) -> str:
    return "E_" + nome.replace("\n", "_")


def rid(nome: str) -> str:
    return "R_" + nome.replace("\n", "_")


def html(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\n", "<BR/>")


def dot() -> str:
    L = ["graph er_concettuale {",
         # layout "a molle" (neato): per uno schema E-R dà un risultato più compatto e con meno
         # incroci rispetto al layout gerarchico
         '  graph [layout=neato, splines=true, overlap=false, sep="+18", esep="+6", mode=major, model=subset,',
         '         len=1.4, fontname="Helvetica",',
         '         label=<<B>Registro NIS2 / ACN - schema concettuale (Entità-Relazione)</B><BR/>'
         '<FONT POINT-SIZE="11">identificatori sottolineati; cardinalità (min,max) di partecipazione; '
         '/ = attributo derivato</FONT>>, labelloc=t, fontsize=20, pad=0.3];',
         '  node [fontname="Helvetica", fontsize=11];',
         '  edge [fontname="Helvetica", fontsize=10, color="#455A64", fontcolor="#B71C1C"];']
    for nome, (idf, attr, col) in ENTITA.items():
        righe = [f'<TR><TD BGCOLOR="#263238"><FONT COLOR="white"><B>{html(nome)}</B></FONT></TD></TR>',
                 f'<TR><TD ALIGN="LEFT"><U>{html(idf)}</U></TD></TR>']
        righe += [f'<TR><TD ALIGN="LEFT">{"<I>" + html(a) + "</I>" if a.startswith("/") else html(a)}</TD></TR>'
                  for a in attr]
        L.append(f'  {ident(nome)} [shape=plaintext, label=<<TABLE BORDER="1" CELLBORDER="0" CELLSPACING="0" '
                 f'CELLPADDING="3" BGCOLOR="{col}">{"".join(righe)}</TABLE>>];')
    for nome, (parti, attr) in ASSOCIAZIONI.items():
        testo = f"<B>{html(nome)}</B>"
        if attr:
            testo += '<BR/><FONT POINT-SIZE="9" COLOR="#37474F">' + "<BR/>".join(html(a) for a in attr) + "</FONT>"
        L.append(f'  {rid(nome)} [shape=diamond, style=filled, fillcolor="#FFF9C4", margin="0.02,0.02", '
                 f'label=<{testo}>];')
        porte = iter([":n", ":w"])     # associazione ricorsiva: i due rami su lati diversi
        for ent, card, ruolo in parti:
            etichetta = f"{ruolo}\\n{card}" if ruolo else card
            porta = next(porte) if ruolo else ""
            L.append(f'  {rid(nome)} -- {ident(ent)}{porta} [label="{etichetta}"];')
    # vincoli esterni (note)
    L.append('  note [shape=note, style=filled, fillcolor="#FAFAFA", fontsize=10, label=<'
             '<B>Vincoli non esprimibili nel diagramma</B><BR ALIGN="LEFT"/>'
             '• il sottosettore di OPERA_IN appartiene al settore collegato<BR ALIGN="LEFT"/>'
             '• al più un settore principale per organizzazione<BR ALIGN="LEFT"/>'
             '• un solo rappresentante legale, punto di contatto e sostituto per periodo;<BR ALIGN="LEFT"/>'
             '   sostituto diverso dal punto di contatto<BR ALIGN="LEFT"/>'
             '• SUPPORTA, DIPENDE_DA, COPRE: entità della stessa organizzazione<BR ALIGN="LEFT"/>'
             '• DIPENDE_DA è aciclica (grafo orientato aciclico)<BR ALIGN="LEFT"/>'
             '• categoria diversa dalla pre-assegnata ⇒ motivazione obbligatoria<BR ALIGN="LEFT"/>'
             '• servizio del Perimetro ⇒ categoria ALTO ed esclusione dall\'elenco ACN<BR ALIGN="LEFT"/>'
             '• criticità ≥ ALTA ⇒ responsabile obbligatorio<BR ALIGN="LEFT"/>'
             '• profilo INVIATO immutabile; storico delle modifiche append-only<BR ALIGN="LEFT"/>>];')
    L.append("}")
    return "\n".join(L)


# Disposizione manuale per la variante verticale (pollici, origine in basso a sinistra), pensata
# per stare su una pagina A4 con caratteri leggibili; le linee sono tracciate da neato evitando i nodi.
POSIZIONI = {
    "SOTTOSETTORE": (1.4, 20.3), "ARTICOLATO_IN": (3.9, 20.3), "SETTORE": (6.2, 20.3),
    "ADOTTA": (8.1, 20.3), "MODELLO\nCATEGORIZZAZIONE": (10.3, 20.3), "PREASSEGNA": (13.0, 18.7),
    "CATEGORIA\nRILEVANZA": (11.3, 16.9), "MACRO_AREA": (15.0, 16.9),
    "OPERA_IN": (6.2, 18.2), "ORGANIZZAZIONE": (6.2, 15.4), "GENERA": (3.7, 15.9), "PROFILO_ACN": (1.5, 16.6),
    "CATEGORIZZATO": (11.6, 15.1), "COLLOCATO_IN": (14.9, 15.1), "EROGA": (9.6, 13.9),
    "SERVIZIO": (13.2, 12.8), "RUOLO": (0.9, 12.9), "INCARICO": (2.9, 11.1), "POSSIEDE": (7.6, 11.9),
    "RESPONSABILE\nSERVIZIO": (7.0, 10.0), "SUPPORTA": (12.8, 9.8), "PERSONA": (2.2, 8.4),
    "RESPONSABILE\nASSET": (6.2, 8.0), "ASSET": (9.8, 7.6), "DIPENDE_DA": (13.4, 6.4),
    "REFERENTE\nINTERNO": (1.5, 6.2), "STIPULA": (4.4, 5.9), "REFERENTE\nFORNITORE": (2.4, 4.6),
    "COPRE": (8.6, 4.8), "CONTRATTO\nFORNITURA": (5.8, 3.4), "FORNISCE": (4.6, 1.6),
    "FORNITORE": (2.3, 1.2), "note": (12.4, 2.3),
}


def dot_verticale() -> str:
    """Stesso diagramma con posizioni fissate (neato -n2): le coordinate sono in punti."""
    righe = dot().split("\n")
    righe[1:4] = ['  graph [splines=true, fontname="Helvetica", pad=0.2,',
                  '         label=<<B>Registro NIS2 / ACN - schema concettuale (Entità-Relazione)</B><BR/>'
                  '<FONT POINT-SIZE="11">identificatori sottolineati; cardinalità (min,max); / = attributo derivato</FONT>>,'
                  ' labelloc=t, fontsize=18];']
    out = []
    for r in righe:
        m = re.match(r"  ([ER]_\w+|note) \[", r)
        if m and " -- " not in r:
            chiave = m.group(1)
            nome = next((n for n in list(ENTITA) + list(ASSOCIAZIONI)
                         if chiave in (ident(n), rid(n))), "note")
            x, y = POSIZIONI[nome]
            r = r.replace(" [", f' [pos="{x * 72:.0f},{y * 72:.0f}", ', 1)
        out.append(r)
    testo = "\n".join(out)
    # associazione ricorsiva: rami su lati distinti adatti alla posizione del rombo
    return testo.replace("E_ASSET:n [", "E_ASSET:e [").replace("E_ASSET:w [", "E_ASSET:s [")


def main() -> None:
    IMG.mkdir(parents=True, exist_ok=True)
    p = IMG / "er_concettuale.dot"
    p.write_text(dot(), encoding="utf-8")
    if shutil.which("dot"):
        subprocess.run(["dot", "-Kneato", "-Tsvg", str(p), "-o", str(p.with_suffix(".svg"))], check=True)
        subprocess.run(["dot", "-Kneato", "-Tpng", "-Gdpi=130", str(p), "-o", str(p.with_suffix(".png"))], check=True)
    pv = IMG / "er_concettuale_verticale.dot"
    pv.write_text(dot_verticale(), encoding="utf-8")
    if shutil.which("neato"):
        subprocess.run(["neato", "-n2", "-Tsvg", str(pv), "-o", str(pv.with_suffix(".svg"))], check=True)
        subprocess.run(["neato", "-n2", "-Tpng", "-Gdpi=200", str(pv), "-o", str(pv.with_suffix(".png"))], check=True)
    print(f"Diagramma concettuale: {len(ENTITA)} entità, {len(ASSOCIAZIONI)} associazioni")


if __name__ == "__main__":
    main()
