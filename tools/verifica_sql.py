#!/usr/bin/env python3
"""
Registro NIS2 / ACN - verifica_sql.py

Verifica statica degli script SQL, utile quando non si dispone di un'istanza PostgreSQL
(non sostituisce l'esecuzione reale: vedi scripts/deploy.sh --test).

Controlli:
  1. sintassi lessicale: apici, dollar-quoting, commenti e parentesi bilanciati;
  2. ogni riferimento nis2.<oggetto> corrisponde a una tabella, vista, funzione o dominio
     creato negli script;
  3. ogni riferimento alias.colonna, con alias di una tabella o vista nis2, usa una
     colonna esistente;
  4. le chiamate alle funzioni nis2.* hanno un numero di argomenti compatibile con la firma;
  5. data dictionary completo: COMMENT ON per ogni tabella e ogni colonna;
  6. i codici di dominio citati da vincoli, trigger e viste esistono nei dati di dominio;
  7. nelle viste con UNION ALL tutti i rami producono lo stesso numero di colonne.

Uso:  python3 tools/verifica_sql.py        (codice di uscita 1 in presenza di errori)
"""
from __future__ import annotations

import re
import sys
from collections import defaultdict
from pathlib import Path

RADICE = Path(__file__).resolve().parent.parent
SQL = RADICE / "sql"
FILE_SCHEMA = ["01_schema.sql", "02_indici.sql", "03_trigger.sql", "04_viste_funzioni.sql",
               "05_seed_domini.sql", "06_dati_test.sql", "07_sicurezza.sql"]

errori: list[str] = []
avvisi: list[str] = []


def errore(msg: str) -> None:
    errori.append(msg)


# =============================================================================
# 1. Analisi lessicale: separa istruzioni, rimuove commenti, verifica bilanciamenti
# =============================================================================
def istruzioni(testo: str, nome: str) -> list[str]:
    """Divide in istruzioni SQL (ignorando i meta-comandi psql) e segnala sbilanciamenti.
    Restituisce il testo delle istruzioni con commenti rimossi e stringhe preservate."""
    out, cur = [], []
    i, n = 0, len(testo)
    profondita = 0
    inizio_riga = True
    while i < n:
        c = testo[i]
        if inizio_riga and c == "\\":                      # meta-comando psql: fino a fine riga
            j = testo.find("\n", i)
            j = n if j < 0 else j
            if cur and "".join(cur).strip():
                # \gset termina l'istruzione come un punto e virgola
                if re.match(r"\\gset\b", testo[i:j].strip()) or " \\gset" in testo[i:j]:
                    pass
            i = j
            continue
        if c == "\\" and testo[i:i + 5] == "\\gset":        # \gset a fine istruzione
            out.append("".join(cur)); cur = []; profondita = 0
            j = testo.find("\n", i); i = n if j < 0 else j
            continue
        if c not in " \t":
            inizio_riga = False     # i meta-comandi psql possono essere indentati (blocchi \if)
        if testo.startswith("--", i):
            j = testo.find("\n", i); i = n if j < 0 else j
            continue
        if testo.startswith("/*", i):
            j = testo.find("*/", i + 2)
            if j < 0:
                errore(f"{nome}: commento /* non chiuso"); break
            i = j + 2
            continue
        if c == "'":
            j = i + 1
            while True:
                k = testo.find("'", j)
                if k < 0:
                    errore(f"{nome}: stringa non chiusa vicino a: {testo[i:i + 60]!r}")
                    return out
                if testo[k + 1:k + 2] == "'":
                    j = k + 2
                    continue
                break
            cur.append(testo[i:k + 1]); i = k + 1
            continue
        m = re.match(r"\$([A-Za-z_][A-Za-z0-9_]*)?\$", testo[i:])
        if c == "$" and m:
            tag = m.group(0)
            k = testo.find(tag, i + len(tag))
            if k < 0:
                errore(f"{nome}: dollar-quote {tag} non chiuso")
                return out
            cur.append(testo[i:k + len(tag)]); i = k + len(tag)
            continue
        if c == "(":
            profondita += 1
        elif c == ")":
            profondita -= 1
            if profondita < 0:
                errore(f"{nome}: parentesi chiusa in eccesso vicino a: {''.join(cur)[-80:]!r}")
                profondita = 0
        if c == ";" and profondita == 0:
            out.append("".join(cur)); cur = []
            i += 1
            continue
        if c == "\n":
            inizio_riga = True
        cur.append(c); i += 1
    if profondita != 0:
        errore(f"{nome}: parentesi non bilanciate nell'ultima istruzione")
    if "".join(cur).strip():
        out.append("".join(cur))
    return [s for s in out if s.strip()]


def senza_stringhe(s: str) -> str:
    """Rimuove i commenti e sostituisce il contenuto delle stringhe tra apici con '' .
    I blocchi in dollar-quote sono preservati (il loro corpo è analizzato a parte)."""
    out, i, n = [], 0, len(s)
    while i < n:
        c = s[i]
        if s.startswith("--", i):
            j = s.find("\n", i); i = n if j < 0 else j; continue
        if s.startswith("/*", i):
            j = s.find("*/", i + 2); i = n if j < 0 else j + 2; continue
        if c == "'":
            j = i + 1
            while True:
                k = s.find("'", j)
                if k < 0:
                    k = n - 1; break
                if s[k + 1:k + 2] == "'":
                    j = k + 2; continue
                break
            out.append("''"); i = k + 1; continue
        m = re.match(r"\$([A-Za-z_]*)\$", s[i:])
        if c == "$" and m:
            k = s.find(m.group(0), i + len(m.group(0)))
            k = n if k < 0 else k + len(m.group(0))
            out.append(s[i:k]); i = k; continue
        out.append(c); i += 1
    return "".join(out)


def corpo_dollar(s: str) -> list[str]:
    return [m.group(2) for m in re.finditer(r"(\$[A-Za-z_]*\$)(.*?)\1", s, re.S)]


# =============================================================================
# 2. Catalogo degli oggetti creati
# =============================================================================
tabelle: dict[str, list[str]] = {}          # nome -> colonne
viste: dict[str, list[str]] = {}
funzioni: dict[str, list[tuple[int, int]]] = defaultdict(list)   # nome -> [(min, max)]
domini: set[str] = set()
commenti_tabella: set[str] = set()
commenti_colonna: set[tuple[str, str]] = set()
PAROLE_TIPO = {"NOT", "NULL", "DEFAULT", "GENERATED", "CHECK", "REFERENCES", "PRIMARY", "UNIQUE", "CONSTRAINT"}


def split_top(s: str, sep: str = ",") -> list[str]:
    parti, cur, d, i = [], [], 0, 0
    while i < len(s):
        c = s[i]
        if c == "'":
            j = i + 1
            while True:
                k = s.find("'", j)
                if k < 0:
                    k = len(s) - 1; break
                if s[k + 1:k + 2] == "'":
                    j = k + 2; continue
                break
            cur.append(s[i:k + 1]); i = k + 1; continue
        m = re.match(r"\$([A-Za-z_]*)\$", s[i:])
        if c == "$" and m:
            k = s.find(m.group(0), i + len(m.group(0)))
            k = len(s) if k < 0 else k + len(m.group(0))
            cur.append(s[i:k]); i = k; continue
        if c in "([":
            d += 1
        elif c in ")]":
            d -= 1
        if c == sep and d == 0:
            parti.append("".join(cur)); cur = []
        else:
            cur.append(c)
        i += 1
    parti.append("".join(cur))
    return parti


def blocco_parentesi(s: str, inizio: int) -> tuple[str, int]:
    """Contenuto della parentesi che si apre in s[inizio] e indice successivo alla chiusura."""
    d = 0
    for i in range(inizio, len(s)):
        if s[i] == "(":
            d += 1
        elif s[i] == ")":
            d -= 1
            if d == 0:
                return s[inizio + 1:i], i + 1
    return s[inizio + 1:], len(s)


def colonne_select(sql: str) -> list[str]:
    """Nomi delle colonne prodotte da una SELECT (primo ramo di eventuali UNION)."""
    s = sql.strip()
    m = re.match(r"WITH\s+(RECURSIVE\s+)?", s, re.I)
    if m:
        i = m.end()
        while True:                                   # salta le CTE: nome [(...)] AS (...)
            mm = re.match(r"\s*\w+\s*(\([^)]*\))?\s*AS\s*", s[i:], re.I)
            if not mm:
                break
            i += mm.end()
            _, i = blocco_parentesi(s, s.index("(", i))
            mm2 = re.match(r"\s*,", s[i:])
            if not mm2:
                break
            i += mm2.end()
        s = s[i:].strip()
    m = re.match(r"SELECT\s+(DISTINCT\s+)?", s, re.I)
    if not m:
        return []
    resto = s[m.end():]
    # fine della lista: FROM al livello 0
    d, j, fine = 0, 0, len(resto)
    while j < len(resto):
        c = resto[j]
        if c == "'":
            k = resto.find("'", j + 1)
            while k >= 0 and resto[k + 1:k + 2] == "'":
                k = resto.find("'", k + 2)
            j = (k if k >= 0 else len(resto)) + 1; continue
        if c == "(":
            d += 1
        elif c == ")":
            d -= 1
        elif d == 0 and re.match(r"\bFROM\b", resto[j:j + 5], re.I) and (j == 0 or not resto[j - 1].isalnum() and resto[j - 1] != "_"):
            fine = j; break
        j += 1
    nomi = []
    for voce in split_top(resto[:fine]):
        voce = voce.strip()
        ma = re.search(r"\bAS\s+(\w+)\s*$", voce, re.I)
        if ma:
            nomi.append(ma.group(1).lower())
            continue
        mb = re.search(r"(\w+)\s*$", voce)
        nomi.append(mb.group(1).lower() if mb else "?")
    return nomi


def cataloga(stmt: str) -> None:
    s = stmt.strip()
    m = re.match(r"CREATE\s+TABLE\s+nis2\.(\w+)\s*\(", s, re.I)
    if m:
        corpo, _ = blocco_parentesi(s, m.end() - 1)
        cols = []
        for voce in split_top(corpo):
            voce = voce.strip()
            if not voce or re.match(r"CONSTRAINT\b", voce, re.I):
                continue
            cols.append(voce.split()[0].lower())
        tabelle[m.group(1).lower()] = cols
        return
    m = re.match(r"CREATE\s+(OR\s+REPLACE\s+)?VIEW\s+nis2\.(\w+)\s+AS\s+", s, re.I)
    if m:
        viste[m.group(2).lower()] = colonne_select(s[m.end():])
        return
    m = re.match(r"CREATE\s+(OR\s+REPLACE\s+)?FUNCTION\s+(nis2|nis2_test|pg_temp)\.(\w+)\s*\(", s, re.I)
    if m:
        params, _ = blocco_parentesi(s, m.end() - 1)
        voci = [p for p in split_top(params) if p.strip()]
        minimo = sum(1 for p in voci if not re.search(r"\bDEFAULT\b", p, re.I) and not re.match(r"\s*VARIADIC\b", p, re.I))
        massimo = 10 ** 6 if any(re.match(r"\s*VARIADIC\b", p, re.I) for p in voci) else len(voci)
        funzioni[f"{m.group(2)}.{m.group(3)}".lower()].append((minimo, massimo))
        return
    m = re.match(r"CREATE\s+TABLE\s+(nis2_test\.\w+)", s, re.I)
    if m:
        tabelle_test.add(m.group(1).lower())
        return
    m = re.match(r"CREATE\s+DOMAIN\s+nis2\.(\w+)", s, re.I)
    if m:
        domini.add(m.group(1).lower())
        return
    m = re.match(r"COMMENT\s+ON\s+TABLE\s+nis2\.(\w+)", s, re.I)
    if m:
        commenti_tabella.add(m.group(1).lower())
        return
    m = re.match(r"COMMENT\s+ON\s+COLUMN\s+nis2\.(\w+)\.(\w+)", s, re.I)
    if m:
        commenti_colonna.add((m.group(1).lower(), m.group(2).lower()))


# =============================================================================
# 3-4. Verifica dei riferimenti
# =============================================================================
PAROLE_CHIAVE = {"on", "where", "join", "left", "right", "inner", "cross", "full", "group", "order",
                 "limit", "union", "using", "set", "values", "returning", "lateral", "natural", "for", "and",
                 "or", "as", "select", "from", "with", "having", "window", "except", "intersect", "into"}


GUC = {"data_riferimento", "utente"}          # parametri di sessione nis2.*, non oggetti
tabelle_test: set[str] = set()


def verifica_riferimenti(stmt: str, nome: str) -> None:
    s = senza_stringhe(stmt)
    # corpi delle funzioni in dollar-quote: analizzati come testo SQL
    corpi = [senza_stringhe(c) for c in corpo_dollar(s)]
    testo = re.sub(r"(\$[A-Za-z_]*\$).*?\1", " ", s, flags=re.S) + "\n" + "\n".join(corpi)
    for m in re.finditer(r"\bnis2\.(\w+)", testo):
        ogg = m.group(1).lower()
        if ogg in GUC:
            continue
        if ogg not in tabelle and ogg not in viste and f"nis2.{ogg}" not in funzioni and ogg not in domini:
            # colonne qualificate con lo schema in COMMENT ON COLUMN nis2.t.c sono gestite a parte
            errore(f"{nome}: oggetto inesistente nis2.{ogg}")
    # alias -> relazioni (tabelle o viste) nella stessa istruzione
    alias = defaultdict(set)
    for m in re.finditer(r"\b(?:FROM|JOIN|UPDATE|INTO)\s+nis2\.(\w+)(?:\s+(?:AS\s+)?(\w+))?", testo, re.I):
        rel = m.group(1).lower()
        a = (m.group(2) or "").lower()
        if a and a not in PAROLE_CHIAVE:
            alias[a].add(rel)
        alias[rel].add(rel)
    # alias usati anche per CTE, sottoquery o relazioni non nis2: non verificabili
    ambigui = set()
    for m in re.finditer(r"\b(?:FROM|JOIN)\s+(?!nis2\.)([\w.]+)(?:\s+(?:AS\s+)?(\w+))?", testo, re.I):
        ambigui.add((m.group(2) or m.group(1)).lower())
    for m in re.finditer(r"\)\s+(?:AS\s+)?(\w+)", testo, re.I):
        ambigui.add(m.group(1).lower())
    for a, rels in alias.items():
        if a in ambigui:
            continue
        colonne_note = set()
        for r in rels:
            colonne_note.update(tabelle.get(r, viste.get(r, [])))
        if not colonne_note:
            continue
        for m in re.finditer(rf"(?<![\w.]){re.escape(a)}\.(\w+)\b(?!\s*\()", testo, re.I):
            col = m.group(1).lower()
            if col != "*" and col not in colonne_note:
                errore(f"{nome}: colonna {a}.{col} inesistente in {'/'.join(sorted(rels))}")
    # arità delle chiamate di funzione
    for m in re.finditer(r"\b(nis2|nis2_test|pg_temp)\.(\w+)\s*\(", testo):
        chiave = f"{m.group(1)}.{m.group(2)}".lower()
        if chiave in tabelle_test or m.group(2).lower() in tabelle or m.group(2).lower() in viste:
            continue
        if chiave not in funzioni:
            if m.group(1) != "nis2" and chiave not in funzioni:
                errore(f"{nome}: funzione inesistente {chiave}")
            continue
        args, _ = blocco_parentesi(testo, m.end() - 1)
        n = 0 if not args.strip() else len(split_top(args))
        if not any(lo <= n <= hi for lo, hi in funzioni[chiave]):
            errore(f"{nome}: {chiave} chiamata con {n} argomenti (firme: {funzioni[chiave]})")


# =============================================================================
# 6. Codici di dominio
# =============================================================================
def codici_seed(tabella: str, istr: list[str]) -> set[str]:
    """Primo valore (codice) di ogni riga dell'INSERT nella tabella di dominio."""
    for s in istr:
        m = re.match(rf"\s*INSERT INTO nis2\.{tabella}\s*\([^)]*\)\s*VALUES", s, re.I)
        if m:
            codici = set()
            for riga in split_top(s[m.end():]):
                mm = re.match(r"\s*\(\s*'([^']+)'", riga)
                if mm:
                    codici.add(mm.group(1))
            return codici
    return set()


def main() -> int:
    testi = {f: (SQL / f).read_text(encoding="utf-8") for f in FILE_SCHEMA if (SQL / f).exists()}
    altri = sorted(list((SQL / "test").glob("*.sql")) + list((SQL / "query").glob("*.sql")) +
                   [SQL / "00_installa.sql", SQL / "99_disinstalla.sql"])
    tutte = {}
    for f, t in testi.items():
        tutte[f] = istruzioni(t, f)
    for p in altri:
        tutte[str(p.relative_to(SQL))] = istruzioni(p.read_text(encoding="utf-8"), str(p.relative_to(SQL)))
    for stm in tutte.values():
        for s in stm:
            cataloga(s)
            for corpo in corpo_dollar(s):               # funzioni create dentro blocchi (non usato)
                pass
    inizio_valido = re.compile(r"\s*(CREATE|COMMENT|INSERT|SELECT|UPDATE|DELETE|BEGIN|COMMIT|ROLLBACK|SET|DO|"
                               r"GRANT|REVOKE|DROP|ALTER|WITH|TRUNCATE)\b", re.I)
    for f, stm in tutte.items():
        for s in stm:
            # euristiche contro apici o dollar-quote disallineati
            pulita = senza_stringhe(s)
            if not inizio_valido.match(pulita):
                errore(f"{f}: istruzione con inizio inatteso (apice non chiuso?): {pulita.strip()[:70]!r}")
            for lit in re.findall(r"'(?:[^']|'')*'", re.sub(r"(\$[A-Za-z_]*\$).*?\1", "", s, flags=re.S)):
                if re.search(r"\n\s*(CREATE|INSERT INTO|COMMENT ON|SELECT)\s", lit):
                    errore(f"{f}: stringa che ingloba codice SQL (apice non chiuso?): {lit[:70]!r}")
            # i corpi in dollar-quote (funzioni, blocchi DO, SQL dei test) sono ricontrollati
            for corpo in corpo_dollar(s):
                istruzioni(corpo, f"{f} (corpo di {pulita.strip()[:40]!r})")
            if re.match(r"\s*COMMENT\s+ON\s+(COLUMN|CONSTRAINT)", s, re.I):
                continue
            verifica_riferimenti(s, f)

    # 5. data dictionary
    for t, cols in tabelle.items():
        if t not in commenti_tabella:
            errore(f"data dictionary: manca COMMENT ON TABLE nis2.{t}")
        for c in cols:
            if (t, c) not in commenti_colonna:
                errore(f"data dictionary: manca COMMENT ON COLUMN nis2.{t}.{c}")
    for t, c in commenti_colonna:
        if t in tabelle and c not in tabelle[t]:
            errore(f"data dictionary: commento su colonna inesistente nis2.{t}.{c}")

    # 6. codici di dominio usati da schema, trigger e viste
    seed = tutte.get("05_seed_domini.sql", [])
    ruoli = codici_seed("ruolo", seed)
    tipi_asset = codici_seed("tipo_asset", seed)
    categorie = codici_seed("categoria_rilevanza", seed)
    modelli = codici_seed("modello_categorizzazione", seed)
    codice = "\n".join(testi.get(f, "") for f in ("01_schema.sql", "03_trigger.sql", "04_viste_funzioni.sql"))
    for r in ("RAPPR_LEGALE", "PDC", "SPDC"):
        if r not in ruoli:
            errore(f"dominio: ruolo {r} usato nei vincoli ma assente dai dati di dominio")
    for t in ("IP_PUBBLICO", "DOMINIO"):
        if t not in tipi_asset:
            errore(f"dominio: tipo asset {t} usato nelle viste ma assente")
    if "ALTO" not in categorie or not {"ALL1", "ALL2"} <= modelli:
        errore("dominio: categorie o modelli di categorizzazione incompleti")
    if "'ALL2'" not in codice:
        errore("dominio: modello residuale ALL2 non referenziato")

    # 7. rami UNION ALL delle viste
    for f, stm in tutte.items():
        for s in stm:
            m = re.match(r"\s*CREATE\s+(?:OR\s+REPLACE\s+)?VIEW\s+nis2\.(\w+)\s+AS", s, re.I)
            if not m:
                continue
            rami, cur, d = [], "", 0
            for pezzo in re.split(r"(\(|\)|\bUNION\s+ALL\b)", senza_stringhe(s[m.end():]), flags=re.I):
                if pezzo == "(":
                    d += 1
                elif pezzo == ")":
                    d -= 1
                if pezzo and re.fullmatch(r"UNION\s+ALL", pezzo, re.I) and d == 0:
                    rami.append(cur); cur = ""; continue
                cur += pezzo or ""
            rami.append(cur)
            conti = {len(colonne_select(r)) for r in rami}
            if len(conti) > 1:
                errore(f"{f}: vista {m.group(1)} con rami UNION di ampiezza diversa {sorted(conti)}")

    # riepilogo
    n_istr = sum(len(v) for v in tutte.values())
    print(f"File analizzati: {len(tutte)}  istruzioni: {n_istr}")
    print(f"Oggetti: {len(tabelle)} tabelle, {len(viste)} viste, "
          f"{sum(1 for k in funzioni if k.startswith('nis2.'))} funzioni nis2, {len(domini)} domini")
    print(f"Data dictionary: {len(commenti_tabella)} commenti di tabella, {len(commenti_colonna)} di colonna")
    for a in avvisi:
        print("AVVISO:", a)
    if errori:
        for e in errori:
            print("ERRORE:", e)
        print(f"\n{len(errori)} errori")
        return 1
    print("Nessun errore rilevato")
    return 0


if __name__ == "__main__":
    sys.exit(main())
