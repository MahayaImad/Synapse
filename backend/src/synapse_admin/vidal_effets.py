"""Effets indésirables VIDAL par appareil, pour les produits d'une ordonnance (données VIDAL telles quelles, aucun LLM).

Publication (`ecrire_effets`, appelée par `vidal_analyse.publier`) : effets des seuls groupes de DC liés à un produit
de la nomenclature, fréquences VIDAL (libellé et rang) et noms d'appareils. VIDAL ne fournit que le numéro de
l'appareil (`sideeffect.apparatusId`) : son nom vient du fichier `vidal_appareils.yaml`, validé par le pharmacien.
Un numéro sans nom validé s'affiche « Appareil VIDAL n° … », un effet sans appareil « Non classé » : jamais de nom
inventé.

Lecture (`effets`) : pour chaque produit, ses effets ; s'il est lié à plusieurs groupes, chaque effet garde la
fréquence la plus élevée citée (une fréquence précisée l'emporte sur une fréquence non précisée).
"""
from __future__ import annotations

import sqlite3
from dataclasses import dataclass
from pathlib import Path

import yaml

NON_CLASSE = "Non classé"
FICHIER_APPAREILS = Path(__file__).with_name("vidal_appareils.yaml")

SCHEMA = """
CREATE TABLE appareil (id INTEGER PRIMARY KEY, nom TEXT);
CREATE TABLE frequence (id INTEGER PRIMARY KEY, nom TEXT, rang INTEGER);
CREATE TABLE effet (id INTEGER PRIMARY KEY, nom TEXT, appareil INTEGER);
CREATE TABLE groupe_effet (groupe INTEGER, effet INTEGER, frequence INTEGER);
CREATE INDEX groupe_effet_groupe ON groupe_effet (groupe);
"""


def appareils_valides(path: Path = FICHIER_APPAREILS) -> dict[int, str]:
    """Noms d'appareils validés (`id: nom`) ; fichier absent ou vide : aucun nom."""
    if not Path(path).exists():
        return {}
    doc = yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}
    return {int(k): str(v).strip() for k, v in (doc.get("appareils") or {}).items() if v and str(v).strip()}


def nom_appareil(appareil: int | None, noms: dict[int, str]) -> str:
    if appareil is None:
        return NON_CLASSE
    return noms.get(appareil) or f"Appareil VIDAL n° {appareil}"


def ecrire_effets(sortie: sqlite3.Connection, vidal: Path, groupes: set[int], noms: dict[int, str]) -> int:
    """Copie les effets des groupes utilisés dans le fichier d'analyse ; renvoie le nombre de liens écrits."""
    sortie.executescript(SCHEMA)
    v = sqlite3.connect(f"file:{vidal}?mode=ro", uri=True)
    try:
        tables = {t for (t,) in v.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        if not {"frequency", "sideeffect", "commonnamegroup_sideeffect"} <= tables:
            return 0
        sortie.executemany("INSERT INTO frequence VALUES (?,?,?)",
                           v.execute("SELECT frequencyid, name, ranking FROM frequency"))
        liens = [(g, e, f) for g, e, f in v.execute(
            "SELECT commonnamegroupId, sideEffectId, frequency FROM commonnamegroup_sideeffect") if g in groupes]
        utiles = {e for _, e, _ in liens}
        effets_ = [(e, n, a) for e, a, n in v.execute("SELECT sideEffectId, apparatusId, name FROM sideeffect")
                   if e in utiles]
    finally:
        v.close()
    sortie.executemany("INSERT INTO effet VALUES (?,?,?)", effets_)
    sortie.executemany("INSERT INTO appareil VALUES (?,?)",
                       [(a, nom_appareil(a, noms)) for a in sorted({a for _, _, a in effets_ if a is not None})])
    sortie.executemany("INSERT INTO groupe_effet VALUES (?,?,?)", liens)
    return len(liens)


def fusion(a: int | None, b: int | None, rangs: dict[int, int]) -> int | None:
    """Fréquence retenue entre deux groupes : la plus élevée (plus petit rang) ; une précisée prime sur None."""
    if a is None or b is None:
        return a if b is None else b
    return a if rangs.get(a, 99) <= rangs.get(b, 99) else b


@dataclass
class Effets:
    produits: list[dict]      # {id, marque, liaison_a_verifier, sans_donnees}
    appareils: list[dict]     # {id, nom, effets: [{id, nom, produits: [{id, frequence}]}]}
    frequences: list[dict]    # {id, nom, rang}, du plus fréquent au moins fréquent
    inconnus: list[str]
    source: str


def effets(base: Path, produits: list[str]) -> Effets:
    """Effets indésirables des produits donnés, rangés par appareil. LookupError si la publication n'en a pas."""
    c = sqlite3.connect(f"file:{base}?mode=ro", uri=True)
    try:
        if not c.execute("SELECT 1 FROM sqlite_master WHERE name='groupe_effet'").fetchone():
            raise LookupError("effets indésirables absents de la publication : relancer « vidal publier »")
        meta = dict(c.execute("SELECT cle, valeur FROM meta"))
        frequences = [{"id": i, "nom": n, "rang": r}
                      for i, n, r in c.execute("SELECT id, nom, rang FROM frequence ORDER BY rang, id")]
        rangs = {f["id"]: f["rang"] for f in frequences}
        noms_app = dict(c.execute("SELECT id, nom FROM appareil"))
        par_produit: dict[str, dict[int, int | None]] = {}
        infos, inconnus = [], []
        for pid in dict.fromkeys(produits):
            r = c.execute("SELECT marque, statut, groupes FROM produit WHERE id=?", (pid,)).fetchone()
            if r is None:
                inconnus.append(pid)
                continue
            groupes = [int(g) for g in (r[2] or "").split()]
            vus: dict[int, int | None] = {}
            if groupes:
                for e, f in c.execute(f"SELECT effet, frequence FROM groupe_effet WHERE groupe IN "
                                      f"({','.join('?' * len(groupes))})", groupes):
                    vus[e] = fusion(vus[e], f, rangs) if e in vus else f
            par_produit[pid] = vus
            infos.append({"id": pid, "marque": r[0], "liaison_a_verifier": r[1] == "a_verifier",
                          "sans_donnees": not vus})
        tous = sorted({e for vus in par_produit.values() for e in vus})
        detail = {e: (n, a) for e, n, a in c.execute(
            f"SELECT id, nom, appareil FROM effet WHERE id IN ({','.join('?' * len(tous))})", tous)} if tous else {}
    finally:
        c.close()
    appareils: dict[int | None, dict] = {}
    for e in tous:
        nom, app = detail.get(e, (f"Effet VIDAL n° {e}", None))
        bloc = appareils.setdefault(app, {"id": app, "nom": noms_app.get(app) if app is not None else NON_CLASSE,
                                          "effets": []})
        bloc["nom"] = bloc["nom"] or (NON_CLASSE if app is None else f"Appareil VIDAL n° {app}")
        bloc["effets"].append({"id": e, "nom": nom, "produits": [
            {"id": p["id"], "frequence": par_produit[p["id"]][e]} for p in infos if e in par_produit[p["id"]]]})
    for bloc in appareils.values():
        bloc["effets"].sort(key=lambda x: x["nom"].casefold())
    return Effets(infos, sorted(appareils.values(), key=lambda a: a["nom"].casefold()), frequences, inconnus,
                  f"© VIDAL, livraison {meta.get('vidal_livraison')} ({meta.get('vidal_date')})")
