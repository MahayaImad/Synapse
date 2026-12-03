"""Fiches VIDAL par groupe DCI (`vmp_<groupe>.html`, licence de recherche, fichiers locaux au serveur).

Lecture déterministe du gabarit HTML : chaque rubrique (ancre `h3 id`) devient une suite de blocs au texte exact
(titre, texte, élément de liste, note), avec le niveau de risque affiché par VIDAL (X, III, II, I) quand il existe.
La publication écrit un SQLite dérivé (fiches + passages indexés en plein texte) lu par l'API ; rien n'est embarqué
dans l'app. Tout affichage cite « © VIDAL », la fiche et sa date de révision (exigence de la licence).
"""
from __future__ import annotations

import json
import re
import sqlite3
from dataclasses import asdict, dataclass, field
from datetime import UTC
from pathlib import Path

from bs4 import BeautifulSoup, NavigableString, Tag


class FicheInvalide(ValueError):
    pass


@dataclass
class Bloc:
    type: str                    # titre | texte | element | note
    texte: str
    niveau: str | None = None    # X | III | II | I (niveau de risque VIDAL), sinon None
    rang: int = 0                # titres : 1 = section (h4), 2 = sous-titre (population, couple, système)


@dataclass
class Rubrique:
    code: str                    # identifiant d'ancre VIDAL (ind, dos, con, prec, int, prla, ade…)
    titre: str
    blocs: list[Bloc] = field(default_factory=list)
    grossesse: dict | None = None


@dataclass
class Fiche:
    groupe: int
    titre: str
    modifie_le: str | None
    revise_le: str | None
    atc: str | None
    vigilance: str | None
    rubriques: list[Rubrique]


_NIVEAUX = ("X", "III", "II", "I")


def _txt(node) -> str:
    return " ".join(node.get_text(" ").split()) if isinstance(node, Tag) else " ".join(str(node).split())


def _classes(t: Tag) -> list[str]:
    return t.get("class") or []


def _niveau(t: Tag | None) -> str | None:
    """Niveau porté par une classe `risk-X`, `risk-III`… sur le nœud ou un descendant `.risk`."""
    if t is None:
        return None
    for n in [t, *t.select(".risk")]:
        for c in _classes(n):
            if c.startswith("risk-") and c[5:] in _NIVEAUX:
                return c[5:]
    return None


def _date(jjmmaaaa: str | None) -> str | None:
    if not jjmmaaaa:
        return None
    j, m, a = jjmmaaaa.split("/")
    return f"{a}-{m}-{j}"


class _Lecteur:
    def __init__(self, rubrique: Rubrique):
        self.r = rubrique

    def ajouter(self, type_: str, texte: str, niveau: str | None, rang: int = 0) -> None:
        if texte:
            self.r.blocs.append(Bloc(type_, texte, niveau, rang))

    def visiter(self, n, niveau: str | None) -> None:
        if isinstance(n, NavigableString) or not isinstance(n, Tag):
            return
        cls = _classes(n)
        if "back-to-top" in cls or "severity-level" in cls or n.name in ("h3", "script", "img"):
            return
        if "h-risk" in cls or "drug-interaction-class" in cls:
            niveau = _niveau(n.select_one(".severity-level")) or niveau
        if n.name == "h4":
            return self.ajouter("titre", _txt(n), niveau, 1)
        if "phrasing-cluster-title" in cls:
            return self.ajouter("titre", _txt(n), niveau, 2)
        if n.name == "th" and "iam-couple-title" in cls:
            for p in n.find_all("p"):
                self.ajouter("titre", _txt(p), niveau, 2)
            return
        if n.name == "tr" and n.select_one("td.risk-behavior-title"):
            tds = n.find_all("td", recursive=False)
            return self.ajouter("element", f"{_txt(tds[0])} : {_txt(tds[1])}" if len(tds) > 1 else _txt(tds[0]), niveau)
        if n.name == "ul" and "drug-interaction-class-disclaimer" in cls:
            for li in n.find_all("li"):
                self.ajouter("note", _txt(li), None)
            return
        if n.name == "table" and "adverse-effects" in cls:
            return self.effets(n)
        if n.name == "table" and "pregnancy" in cls:
            if self.r.grossesse is None:
                self.r.grossesse = _grossesse(n)
            return
        if n.name == "li":
            return self.ajouter("element", _txt(n), niveau)
        if n.name in ("p", "u", "strong"):
            return self.ajouter("texte", _txt(n), niveau)
        for c in n.children:
            self.visiter(c, niveau)

    def effets(self, table: Tag) -> None:
        lignes = table.find_all("tr")
        entetes = [_txt(th) for th in lignes[0].find_all("th")][1:] if lignes else []
        for tr in lignes[1:]:
            systeme = tr.find("th")
            self.ajouter("titre", _txt(systeme) if systeme else "", None, 2)
            for entete, td in zip(entetes, tr.find_all("td")):
                items = [_txt(li) for li in td.find_all("li")]
                if items:
                    self.ajouter("element", f"{entete} : {' ; '.join(items)}", None)


def _grossesse(table: Tag) -> dict:
    mois, debut = [], 1
    for td in table.select("td.pregnancy-range"):
        n = int(td.get("colspan") or 1)
        mois.append({"de": debut, "a": debut + n - 1, "niveau": _niveau(td)})
        debut += n
    allait = table.select_one("td.breastfeeding-indicator")
    legendes = {}
    for leg in table.select("span.risk-legend"):
        niv = _niveau(leg)
        lib = " ".join(_txt(c) for c in leg.children if not (isinstance(c, Tag) and "risk" in _classes(c))).strip()
        if niv and lib:
            legendes[niv] = lib
    return {"mois": mois, "allaitement": _niveau(allait) if allait else None, "legendes": legendes}


def lire_fiche(html: str) -> Fiche:
    soup = BeautifulSoup(html, "html.parser")
    mono = soup.select_one("div.mono[id]")
    if mono is None or not str(mono["id"]).isdigit():
        raise FicheInvalide("bloc « mono » avec identifiant de groupe introuvable")
    groupe = int(mono["id"])
    pied = re.search(r"VMP id\s*:\s*(\d+)", _txt(mono.select_one("div.footer") or mono))
    if not pied or int(pied.group(1)) != groupe:
        raise FicheInvalide(f"identifiant du pied de page différent du groupe {groupe}")
    h1 = mono.select_one(".drugs-molecule-title h1")
    dates = mono.select_one("p.revision-last-update-date")
    md = re.search(r"modification\s*:\s*(\d\d/\d\d/\d{4})", _txt(dates)) if dates else None
    rv = re.search(r"Révision\s*:\s*(\d\d/\d\d/\d{4})", _txt(dates)) if dates else None
    atc = mono.select_one("div.atc-hierarchy.leaf")
    vig = mono.select_one("img[src*=vigilance]")
    vig_p = vig.find_next_sibling("p") if vig else None
    rubriques = []
    for div in mono.select("div.rubric"):
        h3 = div.find("h3", id=True)
        if h3 is None:
            continue
        r = Rubrique(h3["id"], _txt(h3))
        lecteur = _Lecteur(r)
        for c in div.children:
            lecteur.visiter(c, None)
        rubriques.append(r)
    return Fiche(groupe, _txt(h1) if h1 else "", _date(md.group(1) if md else None),
                 _date(rv.group(1) if rv else None), _txt(atc) if atc else None,
                 _txt(vig_p) if vig_p else None, rubriques)


def passages(fiche: Fiche) -> list[tuple[str, str, str, str | None]]:
    """(rubrique, contexte, texte, niveau) : chaque texte et élément, avec les titres au-dessus de lui pour contexte."""
    out = []
    for r in fiche.rubriques:
        section, sous, dernier_sous = "", [], False
        for b in r.blocs:
            if b.type == "titre":
                if b.rang == 1:
                    section, sous = b.texte, []
                else:
                    sous = sous + [b.texte] if dernier_sous else [b.texte]
                dernier_sous = b.rang == 2
                continue
            dernier_sous = False
            if b.type == "note":
                continue
            ctx = " > ".join(x for x in (r.titre, section, " ; ".join(sous)) if x)
            out.append((r.code, ctx, b.texte, b.niveau))
        out.extend((r.code, r.titre, texte, niveau) for texte, niveau in lignes_grossesse(r.grossesse))
    return out


def lignes_grossesse(g: dict | None) -> list[tuple[str, str]]:
    """Grille grossesse / allaitement en lignes lisibles (« Grossesse (mois 1 à 3) : Déconseillé »), avec niveau."""
    if not g:
        return []
    lib = g["legendes"]
    out = []
    for p in g["mois"]:
        periode = f"mois {p['de']}" if p["de"] == p["a"] else f"mois {p['de']} à {p['a']}"
        out.append((f"Grossesse ({periode}) : {lib.get(p['niveau'], p['niveau'])}", p["niveau"]))
    if g["allaitement"]:
        out.append((f"Allaitement : {lib.get(g['allaitement'], g['allaitement'])}", g["allaitement"]))
    return out


def fiche_json(fiche: Fiche) -> dict:
    return {"rubriques": [{"code": r.code, "titre": r.titre, "grossesse": r.grossesse,
                           "blocs": [{k: v for k, v in asdict(b).items() if k != "rang"} for b in r.blocs]}
                          for r in fiche.rubriques]}


_SCHEMA = """
CREATE TABLE meta (cle TEXT PRIMARY KEY, valeur TEXT);
CREATE TABLE fiche (groupe INTEGER PRIMARY KEY, titre TEXT, modifie_le TEXT, revise_le TEXT, atc TEXT, vigilance TEXT,
                    contenu TEXT);
CREATE TABLE passage (id INTEGER PRIMARY KEY, groupe INTEGER, rubrique TEXT, contexte TEXT, texte TEXT, niveau TEXT);
CREATE INDEX passage_groupe ON passage (groupe);
CREATE VIRTUAL TABLE passage_fts USING fts5(groupe UNINDEXED, rubrique UNINDEXED, contexte, texte, niveau UNINDEXED,
                                            content='passage', content_rowid='id',
                                            tokenize='unicode61 remove_diacritics 2');
"""


def _numero(p: Path) -> int:
    m = re.fullmatch(r"vmp_(\d+)\.html", p.name)
    return int(m.group(1)) if m else -1


def publier_fiches(dossier: Path, sortie: Path, vidal_info: dict) -> dict:
    """Lit tous les `vmp_<groupe>.html` du dossier et écrit le SQLite des fiches ; renvoie un résumé."""
    from datetime import datetime
    fichiers = sorted((p for p in Path(dossier).iterdir() if _numero(p) >= 0), key=_numero)
    sortie = Path(sortie)
    tmp = sortie.with_suffix(".tmp")
    tmp.unlink(missing_ok=True)
    o = sqlite3.connect(tmp)
    o.executescript(_SCHEMA)
    n, invalides, total = 0, [], 0
    for p in fichiers:
        try:
            f = lire_fiche(p.read_text(encoding="utf-8"))
            if f.groupe != _numero(p):
                raise FicheInvalide("nom de fichier différent du groupe")
        except (FicheInvalide, UnicodeDecodeError):
            invalides.append(p.name)
            continue
        o.execute("INSERT INTO fiche VALUES (?,?,?,?,?,?,?)",
                  (f.groupe, f.titre, f.modifie_le, f.revise_le, f.atc, f.vigilance,
                   json.dumps(fiche_json(f), ensure_ascii=False)))
        ps = passages(f)
        o.executemany("INSERT INTO passage (groupe, rubrique, contexte, texte, niveau) VALUES (?,?,?,?,?)",
                      [(f.groupe, *x) for x in ps])
        n += 1
        total += len(ps)
    o.execute("INSERT INTO passage_fts(passage_fts) VALUES ('rebuild')")
    o.executemany("INSERT INTO meta VALUES (?,?)", [
        ("vidal_date", str(vidal_info.get("date"))), ("vidal_livraison", str(vidal_info.get("livraison"))),
        ("fiches", str(n)), ("publie_le", datetime.now(UTC).isoformat(timespec="seconds"))])
    o.commit()
    o.close()
    tmp.replace(sortie)
    return {"fiches": n, "invalides": invalides, "passages": total}
