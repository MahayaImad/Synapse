"""Analyse des interactions à partir de VIDAL (règles déterministes, aucun LLM).

Trois étapes :
1. forme algérienne → voie VIDAL (`voie_de_forme`) ;
2. produit algérien → groupes de DC VIDAL de même composition (molécules de base) et de voie compatible
   → classes d'interaction (`lier_produits`) ;
3. publication d'un fichier SQLite dérivé (`publier`) puis analyse d'une liste de produits (`analyser`).
Le fichier dérivé reste sur le serveur (licence VIDAL de recherche) ; le pharmacien décide toujours.
"""
from __future__ import annotations

import re
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path

import yaml

from .normalize import strip_accents

GRAVITES = {40: "contre-indication", 30: "association déconseillée", 20: "précaution d'emploi",
            10: "à prendre en compte"}

# --- 1. Forme → voie ------------------------------------------------------------------------------------------------

# Ordre important : du plus spécifique au plus général (« comprimé vaginal » avant « comprimé »).
_REGLES_VOIE: list[tuple[str, str]] = [
    (r"\bTRANSDERM|\bPATCH|\bDISPOSITIF TRANSDERM|\bEMPLATRE", "transdermique"),
    (r"\bVAGIN|\bOVULE|\bINTRA ?VAGIN|\bANNEAU|\bINTRA ?UTERIN|\bSTERILET", "vaginale"),
    (r"\bSUPP[O0]|\bRECT|\bLAVEMENT|\bINTRARECT|\bCANULE RECT", "rectale"),
    (r"\bLENTILLE|\bCOLL?Y|\bOPHT|\bOCULAIRE|\bINTRA ?OCUL|\bINTRAVITRE|\bOEIL", "ophtalmique"),
    (r"\bAURI|\bAURC|\bOTIQUE|\bOREILLE", "auriculaire"),
    (r"\bNASAL|\bNAS\b|\bNARINE|\bENDONASAL|\bPULV\w* NAS|\bENDO ?SINU", "nasale"),
    (r"\bINHA|\bNEB\b|\bINTRATRACH|\bENDOTRACHEO|\bAEROSOL|\bAERO\b|\bNEBULIS|\bPOUDRE P INHAL|\bPDRE P INHAL|\bTURBUHALER|\bDISKUS|\bEASYHALER", "inhalee"),
    (r"\bSUB ?LING|\bPERLINGU", "sublinguale"),
    (r"\bDENT|\bGINGIV|\bCARPULE", "dentaire"),
    (r"\bBUCC|\bBAIN (?:DE )?BOUCHE|\bCOLLU|\bGARGAR|\bCOLLUTOIRE|\bPASTILLE|\bOROMUQ|\bORO ?PHARYN|\bGOMME A MACHER", "buccale"),
    (r"\bINJ|\bPERF|\bINTRAVEIN|\bINTRAMUSC|\bSOUS CUTAN|\bS ?C\b|\bI ?M\b|\bI ?V\b|\bPARENT|\bSERINGUE|\bSTYLO"
     r"|\bLYOPH|\bAMPOULE|\bFLACON P|\bINTRATHEC|\bINTRA ?ARTIC|\bINTRADERM|\bINTRALESION|\bINTRA ?VESIC"
     r"|\bHEMODIAL|\bDIALYSE|\bHEMOFILTR|\bIRRIGATION VESIC|\bSOLUTE|\bPOCHE|\bSOL GLUCOSE|\bSOL PER\b", "parenterale"),
    (r"\bCREME|\bPOMMADE|\bPDE\b|\bGEL DERM|\bDERM|\bLOTION|\bCUTAN|\bSHAMP|\bVERNIS|\bPANSEMENT|\bTULLE|\bEMULSION P APPL"
     r"|\bSOLUTION P APPL|\bSOL P APPL|\bAPPLICATION|\bMOUSSE|\bPATE\b|\bLINIMENT|\bTOPIQUE|\bPOUDRE P USAGE CUT"
     r"|\bPDRE P APPL|\bUSAGE EXTERNE|\bAPPL\w*|\bAPP LOCALE|\bBAUME|\bANTISEPT|\bMOUSSANT", "cutanee"),
    (r"\bCOMP|\bCOM\b|\bCOMRI?P?ME|\bCOMRPIME|\bEFFER|\bCOPRIME|\bDRG\b|\bGRLES|\bSOL OR\b|\bPDRE P (?:ENFANT|NOURRISSON)|\bCP\b|\bCPR|\bGEL\w*ULE|\bGELULE|\bGLE|\bCAPS|\bSIR|\bSIROP|\bBUV|\bSACHET|\bGRANUL|\bLYOC|\bORAL"
     r"|\bSUSP\w* OR|\bPDRE\w* OR|\bGOUTTES? BUV|\bSOL\w* BUV|\bEFFERV|\bDRAGEE|\bPILULE|\bTABLET|\bMACHER"
     r"|\bORODISP|\bPOUDRE P SOL|\bPOUDRE P SUSP|\bELIXIR|\bAMPOULE BUV|\bLAIT\b|\bPOUDRE\b", "orale"),
]
_REGLES_COMPILEES = [(re.compile(rx), voie) for rx, voie in _REGLES_VOIE]


def _norme_forme(forme: str) -> str:
    s = strip_accents(forme or "").upper()
    return " ".join(re.sub(r"[^A-Z0-9]+", " ", s).split())


# Formes trop vagues pour les règles, tranchées par le pharmacien (MAHAYA Imad, 2026-12-02).
_FORMES_EXACTES = {
    "GEL": "cutanee", "EMULSION GEL": "cutanee", "SOL": "cutanee", "PDRE": "cutanee", "TAMPON": "cutanee",
    "P M": "cutanee", "G M": "cutanee", "PM": "cutanee", "GM": "cutanee", "POUDRES ET SOLVANTS POUR COLLE": "cutanee",
    "FORME": "orale", "LIQUIDE": "orale", "LIQUID 1L": "orale", "GELEE": "orale", "SPRAY": "buccale",
    "FLACON": "parenterale", "PDRE ET SOLV": "parenterale", "MECHE IMPREGNEE DANS 1ML DE SOLUTION": "inhalee",
}


def voie_de_produit(forme: str | None, dci: str | None) -> str | None:
    """Voie d'un produit : la forme, corrigée par la DCI quand la forme ne suffit pas."""
    d = _norme_forme(dci or "")
    if "VISQUEUSE" in d:                                  # lidocaïne visqueuse : gel buccal
        return "buccale"
    if "DIALYSE" in d or "HEMODIAL" in d:                 # concentrés et solutions de dialyse
        return "parenterale"
    if re.search(r"\bLAIT\b", d):                         # laits infantiles en « PDRE »
        return "orale"
    return voie_de_forme(forme)


def voie_de_forme(forme: str | None) -> str | None:
    """Voie VIDAL d'une forme algérienne (« COMP. » → orale, « COLLYRE » → ophtalmique) ; None si inconnue."""
    s = _norme_forme(forme or "")
    if not s:
        return None
    if s in _FORMES_EXACTES:
        return _FORMES_EXACTES[s]
    for rx, voie in _REGLES_COMPILEES:
        if rx.search(s):
            return voie
    return None


# Voies VIDAL (telles qu'écrites dans le nom des groupes de DC) → voie canonique.
_VOIES_VIDAL = {
    "orale": "orale", "parenterale": "parenterale", "intraveineuse": "parenterale", "intramusculaire": "parenterale",
    "sous cutanee": "parenterale", "intrathecale": "parenterale", "extracorporelle": "parenterale",
    "intra articulaire": "parenterale", "intradermique": "parenterale", "intravesicale": "parenterale",
    "intracaverneuse": "parenterale", "intra uterine": "vaginale",
    "cutanee": "cutanee", "transdermique": "transdermique", "ophtalmique": "ophtalmique", "intravitreenne": "ophtalmique",
    "intra oculaire": "ophtalmique", "inhalee": "inhalee", "endotracheobronchique": "inhalee", "nasale": "nasale",
    "endosinusale": "nasale", "rectale": "rectale", "vaginale": "vaginale", "sublinguale": "sublinguale",
    "buccale": "buccale", "gingivale": "dentaire", "dentaire": "dentaire", "auriculaire": "auriculaire",
    "intestinale": "orale", "uretrale": "parenterale",
}


def voies_vidal(nom_groupe: str) -> set[str]:
    """Voies canoniques d'un groupe de DC VIDAL d'après son nom (« … ; voie orale + voie parentérale ; … »)."""
    out = set()
    for part in nom_groupe.split(";"):
        part = strip_accents(part).lower().strip()
        if part.startswith("voie"):
            for v in part.split("+"):
                v = " ".join(re.sub(r"[^a-z]+", " ", v.replace("voie", "")).split())
                out.add(_VOIES_VIDAL.get(v, v))
    return out


# --- 2. Index des groupes de DC VIDAL ------------------------------------------------------------------------------

_UNITES_MG = {"g": 1000.0, "mg": 1.0, "µg": 0.001, "μg": 0.001, "ug": 0.001, "mcg": 0.001}


def _mg(qte: float | None, unite: str | None) -> tuple[float, str] | None:
    """Quantité ramenée en mg (ou laissée dans son unité : %, UI…) pour comparer des dosages."""
    if qte is None or unite is None:
        return None
    u = strip_accents(unite).lower().split("/")[0].strip().replace("μ", "µ")
    u = {"ug": "µg", "mcg": "µg", "microgrammes": "µg"}.get(u, u)
    if u in _UNITES_MG:
        return round(float(qte) * _UNITES_MG[u], 6), "mg"
    return round(float(qte), 6), u


@dataclass
class Groupe:
    id: int
    nom: str
    molecules: frozenset[int]                 # molécules de base
    voies: set[str]
    doses: dict[int, tuple[float, str]]       # molécule de base → (quantité, unité normalisée)
    classes: frozenset[int]


@dataclass
class Interaction:
    classe_a: int
    classe_b: int
    gravite: int
    risque: str
    conduite: str


# Mots d'état physique ou d'hydratation à retirer pour retrouver la molécule de base (VIDAL ne la donne pas toujours).
_ETATS = {"micronise", "micronisee", "micronises", "micronisees", "monohydrate", "dihydrate", "trihydrate",
          "tetrahydrate", "pentahydrate", "hexahydrate", "heptahydrate", "sesquihydrate", "hemipentahydrate",
          "hemihydrate", "hydrate", "anhydre", "enrobe", "enrobee", "cristallise", "cristallisee", "sel"}


def _bases(rows: list[tuple[int, str, int | None]]) -> dict[int, int]:
    """Molécule → molécule de base. VIDAL laisse parfois `basemoleculeId` vide pour un sel (« amoxicilline
    trihydrate ») : on retrouve alors la base par le nom, sel retiré, si elle est unique."""
    from .vidal_link import SELS, key
    par_nom: dict[frozenset, set[int]] = {}
    for mid, nom, _ in rows:
        par_nom.setdefault(key(nom), set()).add(mid)
    out = {}
    for mid, nom, b in rows:
        if b:
            out[mid] = b
            continue
        sans_sel = frozenset(t for t in key(nom) if t not in SELS and t not in _ETATS)
        cands = par_nom.get(sans_sel, set()) - {mid} if sans_sel and sans_sel != key(nom) else set()
        out[mid] = next(iter(cands)) if len(cands) == 1 else mid
    for mid in list(out):                                     # base de la base (une fois suffit en pratique)
        out[mid] = out.get(out[mid], out[mid])
    return out


class IndexGroupes:
    def __init__(self, groupes: dict[int, Groupe], classes: dict[int, str], interactions: list[Interaction], info: dict,
                 base: dict[int, int] | None = None):
        self.groupes, self.classes, self.interactions, self.info = groupes, classes, interactions, info
        self.base = base or {}
        self.par_composition: dict[frozenset, list[Groupe]] = {}
        self.par_molecule: dict[int, list[Groupe]] = {}
        for g in groupes.values():
            self.par_composition.setdefault(g.molecules, []).append(g)
            for m in g.molecules:
                self.par_molecule.setdefault(m, []).append(g)

    @classmethod
    def load(cls, path: Path) -> "IndexGroupes":
        c = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
        try:
            base = _bases(c.execute("SELECT moleculeId, name, basemoleculeId FROM molecule").fetchall())
            compo: dict[int, dict[int, tuple[float, str] | None]] = {}
            for gid, mid, qte, unite in c.execute(
                    "SELECT commonNameGroupId, moleculeId, perVolume, perVolumeUnit FROM commonnamegroup_composition"):
                compo.setdefault(gid, {})[base.get(mid, mid)] = _mg(qte, unite)
            classes_groupe: dict[int, set[int]] = {}
            for cid, gid in c.execute("SELECT drugInteractionClassId, commonnamegroupId FROM commonnamegroup_druginteractionclass"):
                classes_groupe.setdefault(gid, set()).add(cid)
            groupes = {}
            for gid, nom in c.execute("SELECT commonNameGroupId, name FROM commonnamegroup"):
                doses = compo.get(gid, {})
                if doses:
                    groupes[gid] = Groupe(gid, nom, frozenset(doses), voies_vidal(nom),
                                          {m: d for m, d in doses.items() if d}, frozenset(classes_groupe.get(gid, ())))
            classes = dict(c.execute("SELECT druginteractionclassId, name FROM druginteractionclass"))
            vus, interactions = set(), []
            for a, b, risque, conduite, grav in c.execute(
                    "SELECT druginteractionclassId1, druginteractionclassId2, riskComment, precautionComment, severity "
                    "FROM interaction"):
                a, b = min(a, b), max(a, b)
                cle = (a, b, grav, risque or "", conduite or "")
                if cle not in vus:                                   # VIDAL écrit chaque couple dans les deux sens
                    vus.add(cle)
                    interactions.append(Interaction(*cle))
            row = c.execute("SELECT DateOfData, livraisonNumber FROM database_info").fetchone()
        finally:
            c.close()
        return cls(groupes, classes, interactions, {"date": row[0], "livraison": row[1]} if row else {}, base)

    def molecule_de_base(self, mid: int) -> int:
        return self.base.get(mid, mid)


# --- 3. Liaison produit → classes ----------------------------------------------------------------------------------

@dataclass
class LiaisonProduit:
    voie: str | None
    statut: str                 # sur | a_verifier | valide | propose
    methode: str                # composition | dosage | voie_unique | composants | union | voie_inconnue | aucun_groupe | absent | decision
    classes: frozenset[int]
    groupes: list[int] = field(default_factory=list)
    couverture: str = "complet"  # complet | partiel | aucun
    non_couverts: list[str] = field(default_factory=list)


def _dose_produit(dosage: str | None) -> tuple[float, str] | None:
    """Premier dosage d'un produit algérien (« 100MG », « 1G/125MG », « 0,05% ») ramené en mg."""
    m = re.match(r"\s*(\d+(?:[.,]\d+)?)\s*(MG|G|ΜG|µG|UG|MCG|%|UI)\b", (dosage or "").upper().replace("Μ", "µ"))
    if not m:
        return None
    return _mg(float(m.group(1).replace(",", ".")), m.group(2).lower())


def _compatibles(groupes: list[Groupe], voie: str | None) -> list[Groupe]:
    return [g for g in groupes if voie in g.voies]


def _par_classes(groupes: list[Groupe]) -> set[frozenset[int]]:
    return {g.classes for g in groupes}


_SYSTEMIQUES = {"orale", "rectale", "parenterale", "sublinguale"}
_EQUIVALENTES = {v: _SYSTEMIQUES - {v} for v in _SYSTEMIQUES}
_EQUIVALENTES["parenterale"] = _EQUIVALENTES["parenterale"] | {"dentaire"}
_EQUIVALENTES["dentaire"] = {"parenterale"}
_EQUIVALENTES["sublinguale"] = _EQUIVALENTES["sublinguale"] | {"buccale"}
_EQUIVALENTES["buccale"] = {"sublinguale"}
_EQUIVALENTES["transdermique"] = {"cutanee"}            # patch de kétoprofène : action locale
_MOTS_VOIE = {
    "orale": r"orale|per os|systemique", "rectale": r"rectale|systemique", "sublinguale": r"sublinguale|systemique",
    "parenterale": r"parenterale|injectable|\bim\b|\biv\b|intraveineuse|intramusculaire|sous ?cutanee|systemique",
    "dentaire": r"dentaire|sous ?cutanee",
    "buccale": r"buccale|bucco|sublinguale|systemique", "transdermique": r"transdermique|cutanee|locale",
    "cutanee": r"cutanee|locale",
}


def classe_compatible(nom: str, voie: str) -> bool:
    """Une classe qui cite une voie (« Digoxine (voie orale) », « … par voie orale », « (voie IM et IV) ») ne vaut que
    pour cette voie ; une classe sans voie vaut pour toutes."""
    n = strip_accents(nom).lower().replace("-", " ")
    if "voie" not in n:
        return True
    return bool(re.search(_MOTS_VOIE.get(voie, re.escape(voie)), n.split("voie", 1)[1]))


def lier_produit(molecules: list[int], manquants: list[str], dosage: str | None, forme: str | None,
                 index: IndexGroupes, dci: str | None = None) -> LiaisonProduit:
    voie = voie_de_produit(forme, dci)
    if not molecules:
        return LiaisonProduit(voie, "sur", "absent", frozenset(), couverture="aucun", non_couverts=manquants)
    couverture = "partiel" if manquants else "complet"
    exacts = [] if manquants else index.par_composition.get(frozenset(molecules), [])
    if exacts:
        if voie is None:
            voies = {frozenset(g.voies) for g in exacts}
            if len(voies) != 1:
                return LiaisonProduit(None, "a_verifier", "voie_inconnue", frozenset().union(*(g.classes for g in exacts)),
                                      [g.id for g in exacts], couverture, manquants)
            voie, methode = sorted(next(iter(voies)))[0], "voie_unique"
        else:
            methode = "composition"
        cand = _compatibles(exacts, voie)
        if cand:
            if len(_par_classes(cand)) == 1:
                return LiaisonProduit(voie, "sur", methode, cand[0].classes, [g.id for g in cand], couverture, manquants)
            dose = _dose_produit(dosage) if len(molecules) == 1 else None
            meme_dose = [g for g in cand if dose and g.doses.get(molecules[0]) == dose]
            if meme_dose and len(_par_classes(meme_dose)) == 1:
                return LiaisonProduit(voie, "sur", "dosage", meme_dose[0].classes, [g.id for g in meme_dose],
                                      couverture, manquants)
            return LiaisonProduit(voie, "a_verifier", "union", frozenset().union(*(g.classes for g in cand)),
                                  [g.id for g in cand], couverture, manquants)
        # Même composition, mais pas par cette voie en France (piroxicam suppositoire, articaïne « injectable ») :
        # groupes d'une voie équivalente, sans les classes propres à une autre voie.
        equiv = [g for g in exacts if g.voies & _EQUIVALENTES.get(voie, set())]
        if equiv:
            classes = frozenset(k for g in equiv for k in g.classes if classe_compatible(index.classes.get(k, ""), voie))
            return LiaisonProduit(voie, "a_verifier", "voie_equivalente", classes, [g.id for g in equiv],
                                  couverture, manquants)
    # Pas de groupe de même composition (ou produit partiel) : classes de chaque molécule seule, même voie.
    if voie is None:
        return LiaisonProduit(None, "a_verifier", "voie_inconnue", frozenset(), [], couverture, manquants)
    classes, groupes, statut, approche, introuvables = set(), [], "sur", False, 0
    filtre = lambda ks: {k for k in ks if classe_compatible(index.classes.get(k, ""), voie)}
    for m in molecules:
        seuls = _compatibles(index.par_composition.get(frozenset({m}), []), voie)
        if seuls:
            if len(_par_classes(seuls)) > 1:
                statut = "a_verifier"
            for g in seuls:
                classes |= g.classes
                groupes.append(g.id)
            continue
        approche = True
        eq = [g for g in index.par_composition.get(frozenset({m}), []) if g.voies & _EQUIVALENTES.get(voie, set())]
        if eq:                                                   # molécule seule, voie équivalente
            for g in eq:
                classes |= filtre(g.classes)
                groupes.append(g.id)
            continue
        # Dernier recours : la molécule n'existe qu'en association chez VIDAL → classes communes à ces groupes.
        voies_ok = {voie} | _EQUIVALENTES.get(voie, set())
        contenant = [g for g in index.par_molecule.get(m, []) if g.voies & voies_ok]
        if contenant:
            classes |= set.intersection(*(filtre(g.classes) for g in contenant))
            groupes.extend(g.id for g in contenant[:5])
        else:
            introuvables += 1
    if introuvables == len(molecules):
        return LiaisonProduit(voie, "a_verifier", "aucun_groupe", frozenset(), [], couverture, manquants)
    if approche or introuvables:
        return LiaisonProduit(voie, "a_verifier", "composants_approches", frozenset(classes), groupes, couverture,
                              manquants)
    return LiaisonProduit(voie, statut, "composants" if statut == "sur" else "union", frozenset(classes), groupes,
                          couverture, manquants)


# --- 4. Publication ------------------------------------------------------------------------------------------------

def _molecules_dci(liaison: Path) -> dict[str, list[tuple[str, list[int] | None]]]:
    doc = yaml.safe_load(Path(liaison).read_text(encoding="utf-8")) or {}
    out = {}
    for d in doc.get("dci") or []:
        comps = []
        for c in d.get("composants") or []:
            mols = ([c["molecule"]] if c.get("molecule") else []) + (c.get("autres_molecules") or [])
            comps.append((c["texte"], [m["id"] for m in mols] or None))
        out[" ".join(str(d["dci"]).upper().split())] = comps
    return out


def _decisions(path: Path | None) -> dict[str, dict]:
    if not path or not Path(path).exists():
        return {}
    return (yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}).get("produits") or {}


def cle_produit(code_dci: str | None, dosage: str | None, forme: str | None) -> str:
    return f"{code_dci or ''}|{dosage or ''}|{forme or ''}"


_SCHEMA = """
CREATE TABLE meta (cle TEXT PRIMARY KEY, valeur TEXT);
CREATE TABLE produit (id TEXT PRIMARY KEY, marque TEXT, dci TEXT, code_dci TEXT, dosage TEXT, forme TEXT, voie TEXT,
                      statut TEXT, methode TEXT, couverture TEXT, non_couverts TEXT, groupes TEXT);
CREATE TABLE classe (id INTEGER PRIMARY KEY, nom TEXT);
CREATE TABLE produit_classe (produit_id TEXT, classe_id INTEGER, PRIMARY KEY (produit_id, classe_id));
CREATE TABLE interaction (classe_a INTEGER, classe_b INTEGER, gravite INTEGER, risque TEXT, conduite TEXT);
CREATE INDEX interaction_ab ON interaction (classe_a, classe_b);
"""


def publier(vidal: Path, nomenclature: Path, liaison: Path, decisions: Path | None, sortie: Path,
            appareils: dict[int, str] | None = None) -> dict[str, int]:
    """Construit le fichier SQLite dérivé d'analyse (interactions et effets indésirables) et la liste des produits à
    vérifier ; renvoie un résumé. `appareils` : noms validés des appareils (défaut : `vidal_appareils.yaml`)."""
    from datetime import datetime, timezone

    from .vidal_effets import appareils_valides, ecrire_effets
    index = IndexGroupes.load(vidal)
    dci_mols = _molecules_dci(liaison)
    decs = _decisions(decisions)
    n = sqlite3.connect(f"file:{nomenclature}?mode=ro", uri=True)
    try:
        meta_n = dict(n.execute("SELECT * FROM meta").fetchall())
        produits = n.execute("SELECT id, marque, dci, code_dci, dosage, forme FROM produit").fetchall()
    finally:
        n.close()
    sortie = Path(sortie)
    tmp = sortie.with_suffix(".tmp")
    tmp.unlink(missing_ok=True)
    o = sqlite3.connect(tmp)
    o.executescript(_SCHEMA)
    resume = {"produits": 0, "sur": 0, "valide": 0, "propose": 0, "a_verifier": 0, "complet": 0, "partiel": 0, "aucun": 0}
    a_verifier, cache = [], {}
    for pid, marque, dci, code, dosage, forme in produits:
        cle = cle_produit(code, dosage, forme)
        if cle not in cache:
            comps = dci_mols.get(" ".join(str(dci or "").upper().split()), [])
            mols = list(dict.fromkeys(index.molecule_de_base(m) for _, ms in comps if ms for m in ms))
            manquants = [t for t, ms in comps if not ms] or ([] if comps else [dci or "?"])
            liaison_p = lier_produit(mols, manquants, dosage, forme, index, dci)
            if cle in decs:
                d = decs[cle]
                gids = [g for g in (d.get("groupes") or []) if g in index.groupes]
                statut = "propose" if str(d.get("par", "")).lower().startswith("claude") else "valide"
                liaison_p = LiaisonProduit(liaison_p.voie, statut, "decision",
                                           frozenset().union(*(index.groupes[g].classes for g in gids)) if gids else frozenset(),
                                           gids, liaison_p.couverture if gids else "aucun", liaison_p.non_couverts)
            cache[cle] = liaison_p
        lp = cache[cle]
        o.execute("INSERT INTO produit VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                  (pid, marque, dci, code, dosage, forme, lp.voie, lp.statut, lp.methode, lp.couverture,
                   " | ".join(lp.non_couverts), " ".join(map(str, lp.groupes))))
        o.executemany("INSERT INTO produit_classe VALUES (?,?)", [(pid, k) for k in sorted(lp.classes)])
        resume["produits"] += 1
        resume[lp.statut] += 1
        resume[lp.couverture] += 1
        if lp.statut == "a_verifier":
            a_verifier.append((cle, pid, marque, dci, dosage, forme, lp.voie or "?", lp.methode,
                               " ; ".join(f"{g} {index.groupes[g].nom}" for g in lp.groupes[:6])))
    resume["effets"] = ecrire_effets(o, vidal, {g for lp in cache.values() for g in lp.groupes},
                                     appareils_valides() if appareils is None else appareils)
    o.executemany("INSERT INTO classe VALUES (?,?)", index.classes.items())
    o.executemany("INSERT INTO interaction VALUES (?,?,?,?,?)",
                  [(i.classe_a, i.classe_b, i.gravite, i.risque, i.conduite) for i in index.interactions])
    o.executemany("INSERT INTO meta VALUES (?,?)", [
        ("nomenclature", meta_n.get("version", "?")), ("vidal_date", str(index.info.get("date"))),
        ("vidal_livraison", str(index.info.get("livraison"))),
        ("publie_le", datetime.now(timezone.utc).isoformat(timespec="seconds"))])
    o.commit()
    o.close()
    tmp.replace(sortie)
    with open(sortie.parent / "produits-a-verifier.tsv", "w", encoding="utf-8") as f:
        f.write("cle\tproduit\tmarque\tdci\tdosage\tforme\tvoie\tmethode\tgroupes_vidal\n")
        f.writelines("\t".join(str(v) for v in r) + "\n" for r in sorted(set(
            (r[0],) + r[1:] for r in a_verifier), key=lambda r: r[0]))
    return resume


# --- 5. Analyse ----------------------------------------------------------------------------------------------------

@dataclass
class Alerte:
    produit_a: str
    produit_b: str
    marque_a: str
    marque_b: str
    gravite: int
    libelle: str
    risque: str
    conduite: str
    classes: list[str]
    source: str
    liaison_a_verifier: bool


@dataclass
class NonVerifiable:
    produit: str
    marque: str
    couverture: str
    manquants: list[str]


@dataclass
class Analyse:
    alertes: list[Alerte]
    non_verifiables: list[NonVerifiable]
    inconnus: list[str]
    source: str


def analyser(base: Path, produits: list[str]) -> Analyse:
    """Alertes d'interaction entre les produits donnés (identifiants de la nomenclature)."""
    c = sqlite3.connect(f"file:{base}?mode=ro", uri=True)
    try:
        meta = dict(c.execute("SELECT cle, valeur FROM meta"))
        source = (f"VIDAL {meta.get('vidal_date')}, livraison {meta.get('vidal_livraison')} · "
                  f"nomenclature {meta.get('nomenclature')}")
        info, inconnus = {}, []
        for pid in dict.fromkeys(produits):
            r = c.execute("SELECT marque, statut, couverture, non_couverts FROM produit WHERE id=?", (pid,)).fetchone()
            if r is None:
                inconnus.append(pid)
                continue
            classes = {k for (k,) in c.execute("SELECT classe_id FROM produit_classe WHERE produit_id=?", (pid,))}
            info[pid] = (r[0], r[1], r[2], [m for m in (r[3] or "").split(" | ") if m], classes)
        noms = dict(c.execute("SELECT id, nom FROM classe"))
        ids = list(info)
        alertes = []
        for i, a in enumerate(ids):
            for b in ids[i + 1:]:
                ca, cb = info[a][4], info[b][4]
                vues: dict[tuple, Alerte] = {}
                for k1, k2, grav, risque, conduite in c.execute(
                        "SELECT classe_a, classe_b, gravite, risque, conduite FROM interaction"):
                    if (k1 in ca and k2 in cb) or (k1 in cb and k2 in ca):
                        cle = (grav, risque, conduite)
                        noms_k = [noms.get(k1, str(k1)), noms.get(k2, str(k2))]
                        if cle in vues:
                            vues[cle].classes = sorted(set(vues[cle].classes) | set(noms_k))
                            continue
                        vues[cle] = Alerte(a, b, info[a][0], info[b][0], grav, GRAVITES.get(grav, str(grav)), risque,
                                           conduite, sorted(set(noms_k)), source,
                                           "a_verifier" in (info[a][1], info[b][1]))
                alertes.extend(vues.values())
        alertes.sort(key=lambda al: (-al.gravite, al.marque_a, al.marque_b))
        # Non vérifiable : absent de VIDAL, partiel, ou liaison « à vérifier » restée sans aucune classe
        # (voie inconnue, pas de groupe) — l'absence d'alerte ne doit jamais passer pour « aucune interaction ».
        non_verif = [NonVerifiable(p, v[0], "liaison à vérifier, aucune classe" if v[2] == "complet" else v[2], v[3])
                     for p, v in info.items()
                     if v[2] in ("aucun", "partiel") or (v[1] == "a_verifier" and not v[4])]
    finally:
        c.close()
    return Analyse(alertes, non_verif, inconnus, source)
