#!/usr/bin/env python3
"""
Registro NIS2 / ACN - genera_documentazione.py

Genera la documentazione tecnica leggendo direttamente gli script SQL, così che resti
sempre allineata al codice:
  docs/02_data_dictionary.md    data dictionary (tabelle, colonne, vincoli, indici, trigger)
  docs/img/er_logico.{dot,svg,png}          schema logico completo
  docs/img/er_logico_nucleo.{dot,svg,png}   schema logico senza le tabelle di dominio
  docs/img/er_logico.mmd                     schema logico in sintassi Mermaid (GitHub)

Uso:  python3 tools/genera_documentazione.py      (richiede Graphviz "dot" nel PATH)
"""
from __future__ import annotations

import re
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from verifica_sql import blocco_parentesi, istruzioni, split_top  # noqa: E402

RADICE = Path(__file__).resolve().parent.parent
SQL = RADICE / "sql"
DOCS = RADICE / "docs"
IMG = DOCS / "img"

DOMINIO = ["versione_schema", "modello_categorizzazione", "categoria_rilevanza", "macro_area",
           "categoria_predefinita", "settore", "sottosettore", "ruolo", "tipo_asset",
           "livello_criticita", "tipo_fornitura"]
GRUPPI = [
    ("Versioning degli script", ["versione_schema"]),
    ("Tabelle di dominio (valori normativi)", DOMINIO[1:]),
    ("Anagrafica del soggetto NIS", ["organizzazione", "organizzazione_settore"]),
    ("Persone e responsabilità", ["persona", "incarico"]),
    ("Asset e servizi", ["asset", "servizio", "servizio_asset", "dipendenza_asset"]),
    ("Terze parti", ["fornitore", "contratto_fornitura", "asset_fornitura"]),
    ("Profili e storico", ["profilo_acn", "storico_modifiche"]),
]
PAROLE_FINE_TIPO = r"\b(NOT|NULL|DEFAULT|GENERATED|CHECK|REFERENCES|PRIMARY|UNIQUE|CONSTRAINT)\b"


@dataclass
class Colonna:
    nome: str
    tipo: str
    nullable: bool
    default: str | None
    commento: str = ""


@dataclass
class Vincolo:
    nome: str
    tipo: str            # PK, FK, UNIQUE, CHECK, EXCLUDE
    colonne: list[str]
    definizione: str
    riferimento: tuple[str, list[str]] | None = None
    commento: str = ""


@dataclass
class Tabella:
    nome: str
    colonne: list[Colonna] = field(default_factory=list)
    vincoli: list[Vincolo] = field(default_factory=list)
    indici: list[str] = field(default_factory=list)
    trigger: list[str] = field(default_factory=list)
    commento: str = ""


def pulisci(s: str) -> str:
    return re.sub(r"\s+", " ", s).strip()


def stringa_sql(s: str) -> str:
    m = re.search(r"'((?:[^']|'')*)'\s*$", s.strip())
    return m.group(1).replace("''", "'") if m else ""


def analizza() -> dict[str, Tabella]:
    tab: dict[str, Tabella] = {}
    testo = (SQL / "01_schema.sql").read_text(encoding="utf-8")
    for s in istruzioni(testo, "01_schema.sql"):
        s = s.strip()
        m = re.match(r"CREATE TABLE nis2\.(\w+)\s*\(", s)
        if m:
            t = Tabella(m.group(1))
            corpo, _ = blocco_parentesi(s, m.end() - 1)
            for voce in split_top(corpo):
                voce = pulisci(voce)
                if not voce:
                    continue
                mc = re.match(r"CONSTRAINT (\w+) (.*)", voce)
                if mc:
                    t.vincoli.append(vincolo(mc.group(1), mc.group(2)))
                    continue
                nome, resto = voce.split(" ", 1)
                mt = re.search(PAROLE_FINE_TIPO, resto)
                tipo = resto[:mt.start()].strip() if mt else resto
                md = re.search(r"DEFAULT (.+?)(?= NOT NULL| NULL| CHECK|$)", resto)
                default = md.group(1).strip() if md else None
                if "GENERATED ALWAYS AS IDENTITY" in resto:
                    default = "identity"
                t.colonne.append(Colonna(nome, tipo, "NOT NULL" not in resto, default))
            # PK e colonne IDENTITY sono implicitamente NOT NULL
            pk = {c for v in t.vincoli if v.tipo == "PK" for c in v.colonne}
            for c in t.colonne:
                if c.nome in pk or c.default == "identity":
                    c.nullable = False
            tab[t.nome] = t
            continue
        m = re.match(r"CREATE UNIQUE INDEX (\w+)\s+ON nis2\.(\w+)\s*(.*)", s, re.S)
        if m:
            tab[m.group(2)].indici.append(f"`{m.group(1)}` UNIQUE {pulisci(m.group(3))}")
            continue
        m = re.match(r"COMMENT ON TABLE nis2\.(\w+) IS (.*)", s, re.S)
        if m:
            tab[m.group(1)].commento = stringa_sql(m.group(2))
            continue
        m = re.match(r"COMMENT ON COLUMN nis2\.(\w+)\.(\w+) IS (.*)", s, re.S)
        if m:
            for c in tab[m.group(1)].colonne:
                if c.nome == m.group(2):
                    c.commento = stringa_sql(m.group(3))
            continue
        m = re.match(r"COMMENT ON CONSTRAINT (\w+) ON nis2\.(\w+) IS (.*)", s, re.S)
        if m:
            for v in tab[m.group(2)].vincoli:
                if v.nome == m.group(1):
                    v.commento = stringa_sql(m.group(3))
    # indici (02) e trigger (03)
    for s in istruzioni((SQL / "02_indici.sql").read_text(encoding="utf-8"), "02"):
        m = re.match(r"\s*CREATE INDEX (\w+)\s+ON nis2\.(\w+)\s*(.*)", s, re.S)
        if m:
            tab[m.group(2)].indici.append(f"`{m.group(1)}` {pulisci(m.group(3))}")
    for s in istruzioni((SQL / "03_trigger.sql").read_text(encoding="utf-8"), "03"):
        m = re.match(r"\s*CREATE TRIGGER (\w+)\s+(.*?)\s+ON nis2\.(\w+)\s+FOR EACH (ROW|STATEMENT) "
                     r"EXECUTE FUNCTION nis2\.(\w+)", s, re.S)
        if m:
            tab[m.group(3)].trigger.append(f"`{m.group(1)}` {pulisci(m.group(2))} → `{m.group(5)}()`")
    return tab


def vincolo(nome: str, d: str) -> Vincolo:
    if d.startswith("PRIMARY KEY"):
        cols = [c.strip() for c in re.search(r"\((.*?)\)", d).group(1).split(",")]
        return Vincolo(nome, "PK", cols, d)
    if d.startswith("UNIQUE"):
        cols = [c.strip() for c in re.search(r"\((.*?)\)", d).group(1).split(",")]
        return Vincolo(nome, "UNIQUE", cols, d)
    if d.startswith("FOREIGN KEY"):
        m = re.match(r"FOREIGN KEY \((.*?)\) REFERENCES nis2\.(\w+) \((.*?)\)(.*)", d)
        cols = [c.strip() for c in m.group(1).split(",")]
        return Vincolo(nome, "FK", cols, d, (m.group(2), [c.strip() for c in m.group(3).split(",")]))
    if d.startswith("CHECK"):
        return Vincolo(nome, "CHECK", [], d)
    if d.startswith("EXCLUDE"):
        return Vincolo(nome, "EXCLUDE", [], d)
    return Vincolo(nome, "ALTRO", [], d)


# =============================================================================
# Data dictionary
# =============================================================================
def md_escape(s: str) -> str:
    return s.replace("|", "\\|")


def data_dictionary(tab: dict[str, Tabella]) -> str:
    L = ["# Data dictionary",
         "",
         "> Documento **generato automaticamente** da `tools/genera_documentazione.py` a partire da",
         "> `sql/01_schema.sql`, `sql/02_indici.sql` e `sql/03_trigger.sql` (commenti `COMMENT ON`",
         "> compresi): non modificarlo a mano. Le stesse descrizioni sono consultabili nel database",
         "> con `\\d+ nis2.<tabella>` o interrogando `pg_description`.",
         "",
         "Legenda: **PK** chiave primaria, **FK** chiave esterna, **UQ** vincolo di unicità,",
         "**Null** = la colonna ammette valori nulli.",
         ""]
    tot_col = sum(len(t.colonne) for t in tab.values())
    L += [f"Lo schema `nis2` contiene **{len(tab)} tabelle** e **{tot_col} colonne**.", "", "## Indice", ""]
    for gruppo, nomi in GRUPPI:
        L.append(f"- **{gruppo}**: " + ", ".join(f"[`{n}`](#{n})" for n in nomi))
    L.append("")
    for gruppo, nomi in GRUPPI:
        L += [f"## {gruppo}", ""]
        for n in nomi:
            t = tab[n]
            pk = next((v.colonne for v in t.vincoli if v.tipo == "PK"), [])
            fk = {c: v for v in t.vincoli if v.tipo == "FK" for c in v.colonne}
            uq = {c for v in t.vincoli if v.tipo == "UNIQUE" for c in v.colonne}
            L += [f"### {n}", "", t.commento, "",
                  "| Colonna | Tipo | Null | Default | Chiavi | Descrizione |",
                  "|---|---|:-:|---|---|---|"]
            for c in t.colonne:
                chiavi = []
                if c.nome in pk:
                    chiavi.append("PK")
                if c.nome in fk:
                    r = fk[c.nome].riferimento
                    chiavi.append(f"FK → {r[0]}")
                if c.nome in uq:
                    chiavi.append("UQ")
                L.append(f"| `{c.nome}` | {c.tipo} | {'sì' if c.nullable else ''} | "
                         f"{md_escape(c.default or '')} | {', '.join(chiavi)} | {md_escape(c.commento)} |")
            L.append("")
            altri = [v for v in t.vincoli if v.tipo in ("FK", "UNIQUE", "CHECK", "EXCLUDE")]
            if altri:
                L += ["**Vincoli**", ""]
                for v in altri:
                    nota = f" — {v.commento}" if v.commento else ""
                    L.append(f"- `{v.nome}` ({v.tipo}): `{md_escape(v.definizione)}`{nota}")
                L.append("")
            if t.indici:
                L += ["**Indici secondari**", ""] + [f"- {md_escape(i)}" for i in t.indici] + [""]
            if t.trigger:
                L += ["**Trigger**", ""] + [f"- {i}" for i in t.trigger] + [""]
    return "\n".join(L)


# =============================================================================
# Diagramma logico (Graphviz e Mermaid)
# =============================================================================
COLORI = {"dominio": "#EEF2F7", "anagrafica": "#E3F2FD", "asset": "#E8F5E9",
          "terze": "#FFF3E0", "profili": "#F3E5F5"}


def colore(n: str) -> str:
    if n in DOMINIO:
        return COLORI["dominio"]
    if n in ("organizzazione", "organizzazione_settore", "persona", "incarico"):
        return COLORI["anagrafica"]
    if n in ("asset", "servizio", "servizio_asset", "dipendenza_asset"):
        return COLORI["asset"]
    if n in ("fornitore", "contratto_fornitura", "asset_fornitura"):
        return COLORI["terze"]
    return COLORI["profili"]


def esc(s: str) -> str:
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def dot_logico(tab: dict[str, Tabella], nucleo: bool) -> str:
    nomi = [n for n in tab if not (nucleo and n in DOMINIO)]
    L = ["digraph er_logico {",
         '  graph [rankdir=LR, splines=true, overlap=false, nodesep=0.35, ranksep=1.1, fontname="Helvetica",',
         f'         label="Registro NIS2 / ACN - schema logico{" (nucleo, senza tabelle di dominio)" if nucleo else ""}",'
         ' labelloc=t, fontsize=20];',
         '  node [shape=plaintext, fontname="Helvetica", fontsize=10];',
         '  edge [fontname="Helvetica", fontsize=8, color="#546E7A", dir=both];']
    for n in nomi:
        t = tab[n]
        pk = next((v.colonne for v in t.vincoli if v.tipo == "PK"), [])
        fk = {c for v in t.vincoli if v.tipo == "FK" for c in v.colonne}
        righe = [f'<TR><TD BGCOLOR="#37474F" COLSPAN="2" PORT="t"><FONT COLOR="white"><B>{n}</B></FONT></TD></TR>']
        for c in t.colonne:
            if nucleo and c.nome in ("creato_il", "modificato_il", "modificato_da"):
                continue
            nome = esc(c.nome)
            if c.nome in pk:
                nome = f"<B><U>{nome}</U></B>"
            if c.nome in fk:
                nome = f"<I>{nome}</I>"
            tipo = esc(re.sub(r"\(.*?\)", "", c.tipo)) + ("" if c.nullable else " NN")
            righe.append(f'<TR><TD ALIGN="LEFT">{nome}</TD>'
                         f'<TD ALIGN="LEFT" PORT="{c.nome}"><FONT COLOR="#607D8B">{tipo}</FONT></TD></TR>')
        L.append(f'  {n} [label=<<TABLE BORDER="0" CELLBORDER="1" CELLSPACING="0" CELLPADDING="3" '
                 f'BGCOLOR="{colore(n)}">{"".join(righe)}</TABLE>>];')
    for n in nomi:
        t = tab[n]
        nullable = {c.nome: c.nullable for c in t.colonne}
        uq = [set(v.colonne) for v in t.vincoli if v.tipo in ("UNIQUE", "PK")]
        for v in t.vincoli:
            if v.tipo != "FK" or v.riferimento[0] not in nomi:
                continue
            opzionale = any(nullable.get(c, False) for c in v.colonne)
            coda = "teeodot" if opzionale else "teetee"          # lato padre: 0..1 oppure 1
            unico = any(set(v.colonne) == u for u in uq)
            testa = "teeodot" if unico else "crowodot"           # lato figlio: 0..1 oppure 0..N
            L.append(f'  {n}:{v.colonne[0]}:e -> {v.riferimento[0]}:t:w [arrowhead={coda}, arrowtail={testa}];')
    L.append("}")
    return "\n".join(L)


def mermaid(tab: dict[str, Tabella]) -> str:
    nomi = [n for n in tab if n not in DOMINIO]
    L = ["erDiagram"]
    for n in nomi:
        t = tab[n]
        pk = next((v.colonne for v in t.vincoli if v.tipo == "PK"), [])
        fk = {c for v in t.vincoli if v.tipo == "FK" for c in v.colonne}
        L.append(f"    {n} {{")
        for c in t.colonne:
            if c.nome in ("creato_il", "modificato_il", "modificato_da"):
                continue
            tipo = re.sub(r"\(.*?\)", "", c.tipo).split()[0].replace("nis2.", "").replace("[]", "_array")
            tipo = re.sub(r"\W", "_", tipo)
            chiave = "PK" if c.nome in pk else ("FK" if c.nome in fk else "")
            L.append(f"        {tipo} {c.nome} {chiave}".rstrip())
        L.append("    }")
    for n in nomi:
        t = tab[n]
        nullable = {c.nome: c.nullable for c in t.colonne}
        for v in t.vincoli:
            if v.tipo != "FK" or v.riferimento[0] not in nomi:
                continue
            padre = "|o" if any(nullable.get(c, False) for c in v.colonne) else "||"
            L.append(f'    {v.riferimento[0]} {padre}--o{{ {n} : "{v.colonne[0]}"')
    return "\n".join(L)


def rendi(dot: Path) -> None:
    if not shutil.which("dot"):
        print("Graphviz non disponibile: generato solo il sorgente", dot.name)
        return
    for fmt in ("svg", "png"):
        extra = ["-Gdpi=150"] if fmt == "png" else []
        subprocess.run(["dot", f"-T{fmt}", *extra, str(dot), "-o", str(dot.with_suffix("." + fmt))], check=True)


def main() -> None:
    IMG.mkdir(parents=True, exist_ok=True)
    tab = analizza()
    (DOCS / "02_data_dictionary.md").write_text(data_dictionary(tab), encoding="utf-8")
    for nucleo, nome in ((False, "er_logico"), (True, "er_logico_nucleo")):
        p = IMG / f"{nome}.dot"
        p.write_text(dot_logico(tab, nucleo), encoding="utf-8")
        rendi(p)
    (IMG / "er_logico.mmd").write_text(mermaid(tab), encoding="utf-8")
    print(f"Documentazione generata: {len(tab)} tabelle, "
          f"{sum(len(t.colonne) for t in tab.values())} colonne, "
          f"{sum(1 for t in tab.values() for v in t.vincoli if v.tipo == 'FK')} chiavi esterne")


if __name__ == "__main__":
    main()
