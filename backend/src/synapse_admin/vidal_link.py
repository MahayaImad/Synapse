"""Liaison des DCI de la nomenclature algérienne aux molécules VIDAL (règles déterministes, aucun LLM).

Chaque composant d'une DCI reçoit un statut :
- sur          : nom ou synonyme VIDAL identique (ordre des mots et « de » ignorés) ;
- a_verifier   : trouvé par variante (anglais → français), sans le sel, ou par proximité d'écriture ;
- introuvable  : rien d'assez proche, candidats proposés ;
- propose      : choix proposé par Claude (par: « claude … ») ; ne compte pas tant qu'un humain ne l'a pas validé ;
- valide       : décision d'une personne dans le fichier de liaison (choix, par = son nom, le).
"""
from __future__ import annotations

import itertools
import re
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path

import yaml
from rapidfuzz import fuzz, process

from .normalize import strip_accents

STOP = {"de", "d", "du", "des", "l"}
EN_FR = {"alpha": "alfa", "calcium": "calcique", "sodium": "sodique", "potassium": "potassique",
         "magnesium": "magnesique", "hydrochloride": "chlorhydrate", "hcl": "chlorhydrate", "sulphate": "sulfate",
         "hydrobromide": "bromhydrate", "mesylate": "mesilate", "besylate": "besilate", "hydrate": "hydrate"}
SELS = {"chlorhydrate", "hydrochloride", "hcl", "sulfate", "sulphate", "maleate", "acetate", "sodique", "sodium",
        "potassique", "potassium", "calcique", "calcium", "dipotassique", "disodique", "magnesique", "magnesium",
        "mesilate", "mesylate", "besilate", "besylate", "fumarate", "tartrate", "citrate", "phosphate", "succinate",
        "bromhydrate", "hydrobromide", "monohydrate", "dihydrate", "trihydrate", "hemihydrate", "anhydre", "base",
        "nitrate", "lactate", "gluconate", "chlorure", "bromure", "iodure", "oxalate", "malate", "hyclate",
        "monosodique", "trometamol", "dl", "pivalate", "sel", "trihydratee", "monohydratee", "anhydrique", "colloidal"}
SEUIL_APPROCHE = 90
STATUTS = ("introuvable", "a_verifier", "propose", "valide", "sur")


def norm(s: str) -> str:
    return " ".join(re.sub(r"[^a-z0-9]+", " ", strip_accents(s).lower()).split())


def key(s: str) -> frozenset[str]:
    return frozenset(t for t in norm(s).split() if t not in STOP)


def _nettoyer(part: str) -> str:
    """Retire d'un composant ce qui n'est pas le nom de la substance (forme du sel, dosage, ratio…)."""
    m = re.search(r"\bEXP[EÉ]?RIM\w* EN\b(.*)", part)                     # « X EXPRIME EN Y » (et la coquille EXPERIME)
    if m and m.group(1).strip():
        part = m.group(1)
    m = re.search(r"\bQTE CORRESPONDANT\w* EN\b(.*)", part)
    if m and m.group(1).strip():
        part = m.group(1)
    m = re.match(r"\s*SOUS FORME(?: DE| D'| D )?\s*(.*)", part)               # composant qui commence par « SOUS FORME DE »
    if m:
        part = m.group(1)
    else:
        part = re.split(r"\bSOUS FORME\b", part)[0]                         # « X SOUS FORME DE SEL » → X
    part = re.split(r"\s+OU\s+", part)[0]                                  # alternatives : la première
    part = re.sub(r"\bRAPPORT\b.*", " ", part)
    part = re.sub(r"\b\d+(?:[.,]\d+)?\s*(?:MG|G|ΜG|µG|MCG|UI|ML|%)\b", " ", part)
    part = re.sub(r"\bBASE\b", " ", part)
    part = re.sub(r"[*:]+", " ", part)
    return " ".join(part.split()).strip(" ,.-")


def components(dci: str) -> list[str]:
    """Découpe une DCI algérienne en composants ; « X EXPRIME EN Y » garde Y (la substance de référence)."""
    s = re.sub(r"\([^)]*\)", " ", " ".join(dci.upper().split()))
    s = re.sub(r"\bS\s*/\s*F\b", " SOUS FORME ", s)                           # « S/F » = sous forme
    s = re.sub(r"(\d)\s*/\s*(\d)", r"\1÷\2", s)                              # « 8/1 » n'est pas une association
    out = []
    for part in re.split(r"\s*[/+]\s*", s):
        part = _nettoyer(part.replace("÷", "/"))
        if part and not re.fullmatch(r"[\d\s/.,]+", part):
            out.append(part)
    return out


@dataclass
class Molecule:
    id: int
    nom: str
    base_id: int


@dataclass
class Composant:
    texte: str
    statut: str
    methode: str
    molecule: Molecule | None
    base: Molecule | None
    candidats: list[tuple[Molecule, int]] = field(default_factory=list)  # (molécule, score 0–100)
    autres: list[Molecule] = field(default_factory=list)  # composant qui regroupe plusieurs substances (choix « a+b »)

    @property
    def molecule_id(self) -> int | None:
        return None if self.molecule is None else self.molecule.id

    @property
    def base_id(self) -> int | None:
        return None if self.base is None else self.base.id


class VidalIndex:
    def __init__(self, molecules: dict[int, Molecule], noms: dict[frozenset, set[int]],
                 synonymes: dict[frozenset, set[int]], info: dict):
        self.molecules, self.noms, self.synonymes, self.info = molecules, noms, synonymes, info
        self._textes = [(norm(m.nom), m.id) for m in molecules.values()]
        self._textes += [(" ".join(sorted(k)), i) for k, ids in synonymes.items() for i in ids]

    @classmethod
    def load(cls, path: Path) -> "VidalIndex":
        c = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
        try:
            molecules, noms, synonymes = {}, {}, {}
            for mid, name, base in c.execute("SELECT moleculeId, name, basemoleculeId FROM molecule"):
                molecules[mid] = Molecule(mid, name, base or mid)
                noms.setdefault(key(name), set()).add(mid)
            for name, mid in c.execute("SELECT s.name, ms.moleculeId FROM moleculesynonym s "
                                       "JOIN molecule_moleculesynonym ms USING (moleculeSynonymId)"):
                if mid in molecules:
                    synonymes.setdefault(key(name), set()).add(mid)
            row = c.execute("SELECT DateOfData, livraisonNumber FROM database_info").fetchone()
        finally:
            c.close()
        info = {"date": row[0], "livraison": row[1]} if row else {}
        return cls(molecules, noms, synonymes, info)

    def exact(self, k: frozenset) -> tuple[set[int], str]:
        if k in self.noms:
            return self.noms[k], "nom"
        if k in self.synonymes:
            return self.synonymes[k], "synonyme"
        return set(), ""

    def proches(self, texte: str, limit: int = 3) -> list[tuple[Molecule, int]]:
        q = " ".join(sorted(key(texte)))
        vus, out = set(), []
        for (_, mid), score in ((c[0], c[1]) for c in process.extract(
                q, self._textes, processor=lambda x: x[0] if isinstance(x, tuple) else x,
                scorer=fuzz.token_sort_ratio, limit=limit * 4)):
            if mid not in vus:
                vus.add(mid)
                out.append((self.molecules[mid], int(round(score))))
            if len(out) == limit:
                break
        return out


def _variantes(k: frozenset) -> list[frozenset]:
    """Anglais → français (alpha → alfa, calcium → calcique…) et terminaisons sans « e » (ezetimib → ezetimibe)."""
    base = [EN_FR.get(t, t) for t in sorted(k)]
    eligibles = [i for i, t in enumerate(base) if re.search(r"[bcdfgklmnprtvz]$", t)]
    out = []
    for n in range(0, len(eligibles) + 1):
        for combo in itertools.combinations(eligibles, n):
            out.append(frozenset(t + "e" if i in combo else t for i, t in enumerate(base)))
    return [v for v in dict.fromkeys(out) if v != k][:32]


def lier_composant(texte: str, idx: VidalIndex) -> Composant:
    k = key(texte)
    ids, methode = idx.exact(k)
    statut = "sur"
    if not ids:
        statut = "a_verifier"
        for essai, nom_methode in [(v, "variante") for v in _variantes(k)] + \
                                  [(frozenset(t for t in k if t not in SELS), "sans_sel")] + \
                                  [(v, "sans_sel") for v in _variantes(frozenset(t for t in k if t not in SELS))]:
            if essai:
                ids, _ = idx.exact(essai)
                if ids:
                    methode = nom_methode
                    break
    proches = idx.proches(texte)
    if not ids:
        if proches and proches[0][1] >= SEUIL_APPROCHE:
            ids, methode = {proches[0][0].id}, "approche"
        else:
            return Composant(texte, "introuvable", "aucune", None, None, proches)
    trouves = [(idx.molecules[i], 100) for i in sorted(ids)]
    if len(ids) > 1:
        statut, methode = "a_verifier", "plusieurs"
    candidats = (trouves + [p for p in proches if p[0].id not in ids])[:3]
    mol = trouves[0][0]
    base = idx.molecules.get(mol.base_id, mol)
    return Composant(texte, statut, methode, mol, base, candidats if statut != "sur" else [])


def lier_dci(dci: str, idx: VidalIndex) -> list[Composant]:
    return [lier_composant(t, idx) for t in components(dci)]


def _mol(m: Molecule | None) -> dict | None:
    return None if m is None else {"id": m.id, "nom": m.nom}


def load_choices(path: Path) -> dict[tuple[str, str], dict]:
    path = Path(path)
    if not path.exists():
        return {}
    doc = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
    out = {}
    for d in doc.get("dci") or []:
        for comp in d.get("composants") or []:
            if comp.get("choix") not in (None, ""):
                out[(d["dci"], comp["texte"])] = {k: comp.get(k) for k in ("choix", "par", "le", "raison")}
    return out


def _appliquer(c: Composant, decision: dict, dci: str, idx: VidalIndex) -> Composant:
    choix = str(decision["choix"]).strip()
    if not decision.get("par") or not decision.get("le"):
        raise ValueError(f"{dci} / {c.texte} : choix « {choix} » sans `par` ou `le`")
    statut = "propose" if str(decision["par"]).strip().lower().startswith("claude") else "valide"
    if choix == "aucune":
        return Composant(c.texte, statut, "decision", None, None, c.candidats)
    mols = []
    for morceau in (m.strip() for m in choix.split("+")):
        if re.fullmatch(r"m\d+", morceau):
            n = int(morceau[1:])
            if not 1 <= n <= len(c.candidats):
                raise ValueError(f"{dci} / {c.texte} : choix « {morceau} » inconnu (candidats m1–m{len(c.candidats)})")
            mols.append(c.candidats[n - 1][0])
        elif morceau.isdigit() and int(morceau) in idx.molecules:
            mols.append(idx.molecules[int(morceau)])
        else:
            raise ValueError(f"{dci} / {c.texte} : choix « {morceau} » invalide "
                             "(m1…, aucune, un moleculeId VIDAL, ou plusieurs ids séparés par +)")
    mol = mols[0]
    return Composant(c.texte, statut, "decision", mol, idx.molecules.get(mol.base_id, mol), c.candidats, mols[1:])


def _statut_dci(comps: list[Composant]) -> str:
    return min((c.statut for c in comps), key=STATUTS.index) if comps else "introuvable"


def write_liaison(path: Path, dcis: dict[str, list[str]], idx: VidalIndex, nomenclature: str,
                  choix: dict[tuple[str, str], dict]) -> dict[str, int]:
    """Écrit le fichier de liaison (YAML) et la liste compacte à vérifier ; renvoie le nombre de DCI par statut."""
    entrees = []
    for dci, codes in dcis.items():
        comps = []
        for c in lier_dci(dci, idx):
            if (dci, c.texte) in choix:
                c = _appliquer(c, choix[(dci, c.texte)], dci, idx)
            comps.append(c)
        entrees.append((dci, sorted(set(codes)), comps))
    entrees.sort(key=lambda e: (STATUTS.index(_statut_dci(e[2])), e[0]))
    resume = {"sur": 0, "a_verifier": 0, "introuvable": 0, "valide": 0, "propose": 0}
    doc_dci, a_verifier = [], []
    for dci, codes, comps in entrees:
        statut = _statut_dci(comps)
        resume[statut] += 1
        cs = []
        for c in comps:
            d = {"texte": c.texte, "statut": c.statut, "methode": c.methode, "molecule": _mol(c.molecule)}
            if c.base and c.molecule and c.base.id != c.molecule.id:
                d["base"] = _mol(c.base)
            if c.autres:
                d["autres_molecules"] = [_mol(m) for m in c.autres]
            if c.statut != "sur":
                d["candidats"] = [{"ref": f"m{i}", "id": m.id, "nom": m.nom, "score": s}
                                  for i, (m, s) in enumerate(c.candidats, 1)]
                dec = choix.get((dci, c.texte), {})
                d.update(choix=dec.get("choix"), par=dec.get("par"), le=dec.get("le"))
                if dec.get("raison"):
                    d["raison"] = dec["raison"]
            if c.statut in ("a_verifier", "introuvable", "propose"):
                props = " ; ".join(f"m{i} {m.nom} ({s})" for i, (m, s) in enumerate(c.candidats, 1)) or "aucun candidat"
                a_verifier.append(f"{dci} | {c.texte} | {c.statut}:{c.methode} | {props}")
            cs.append(d)
        doc_dci.append({"dci": dci, "codes_dci": codes, "statut": statut, "composants": cs})
    entete = ("# Liaison DCI algériennes → molécules VIDAL. Pour chaque composant à vérifier ou introuvable :\n"
              "# choix = m1 | m2 | m3 (un candidat), un moleculeId VIDAL, plusieurs ids « 5902+2202 », ou « aucune » ; par = votre nom ; le = AAAA-MM-JJ ; raison (facultatif).\n"
              "# Une proposition de Claude (par: claude …) reste « propose » : la valider = remplacer `par` par votre nom.\n"
              "# Relancer `synapse-admin vidal lier` : les décisions sont conservées.\n")
    doc = {"vidal": idx.info, "nomenclature": nomenclature, "resume": resume, "dci": doc_dci}
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(entete + yaml.safe_dump(doc, allow_unicode=True, sort_keys=False, width=200), encoding="utf-8")
    path.with_name(path.stem + "-a-verifier.txt").write_text("\n".join(a_verifier) + "\n", encoding="utf-8")
    return resume


def dcis_de_publication(path: Path) -> tuple[str, dict[str, list[str]]]:
    """Lit une publication SQLite de la nomenclature : version, et DCI → codes DCI."""
    c = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    try:
        meta = dict(c.execute("SELECT * FROM meta").fetchall())
        out: dict[str, list[str]] = {}
        for code, dci in c.execute("SELECT code_dci, dci FROM produit WHERE dci IS NOT NULL AND dci <> ''"):
            out.setdefault(" ".join(dci.upper().split()), []).append(code)
    finally:
        c.close()
    return meta.get("version", "?"), out


# --- Revue et validation en masse -------------------------------------------------------------------------------

PRIORITES = {1: "à vérifier en priorité (à décider, correction, « à confirmer »)",
             2: "absent de VIDAL : interactions non couvertes",
             3: "pas de molécule (absent, fragment, dispositif)",
             4: "liaison simple (coquille, sel, nom anglais)"}
_ALERTE = re.compile(r"FAUX|vérifier|à confirmer|à signaler", re.IGNORECASE)


def _par_claude(comp: dict) -> bool:
    return str(comp.get("par") or "").strip().lower().startswith("claude")


def priorite(comp: dict) -> int:
    """Ordre de relecture d'un composant non sûr : 1 = le plus risqué."""
    raison = comp.get("raison") or ""
    if comp.get("choix") in (None, "") or comp.get("statut") in ("a_verifier", "introuvable") or _ALERTE.search(raison):
        return 1
    if "NON couvert" in raison:
        return 2
    if str(comp.get("choix")).strip() == "aucune":
        return 3
    return 4


def _lire(path: Path) -> tuple[str, dict]:
    txt = Path(path).read_text(encoding="utf-8")
    return "".join(l for l in txt.splitlines(True) if l.startswith("#")), yaml.safe_load(txt)


def ecrire_revue(liaison: Path, sortie: Path) -> list[dict]:
    """Liste de relecture (TSV, s'ouvre dans Excel) des composants proposés par Claude ou encore à décider."""
    _, doc = _lire(liaison)
    lignes = []
    for d in doc.get("dci") or []:
        for c in d.get("composants") or []:
            if c.get("statut") == "sur" or (c.get("statut") == "valide" and not _par_claude(c)):
                continue
            mols = ([c["molecule"]] if c.get("molecule") else []) + (c.get("autres_molecules") or [])
            prop = " + ".join(f"{m['id']} {m['nom']}" for m in mols) or (c.get("choix") or "")
            lignes.append({"priorite": priorite(c), "dci": d["dci"], "codes_dci": " ".join(d.get("codes_dci") or []),
                           "composant": c["texte"], "proposition": prop, "raison": c.get("raison") or ""})
    lignes.sort(key=lambda l: (l["priorite"], l["dci"], l["composant"]))
    import csv
    with open(sortie, "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(["priorite", "dci", "codes_dci", "composant", "proposition", "raison"])
        w.writerows([l[k] for k in ("priorite", "dci", "codes_dci", "composant", "proposition", "raison")] for l in lignes)
    return lignes


def valider(liaison: Path, par: str, le: str, priorites: set[int] | None = None, composants: set[str] | None = None,
            simulation: bool = False) -> int:
    """Signe au nom de `par` les propositions de Claude choisies (par priorité et/ou par composant).

    Ne touche ni aux choix déjà signés par une personne, ni aux composants sans choix. Renvoie le nombre de composants
    validés ; relancer `vidal lier` ensuite recalcule les statuts."""
    if not par.strip() or par.strip().lower().startswith("claude"):
        raise ValueError("`par` doit être le nom de la personne qui valide")
    if not priorites and not composants:
        raise ValueError("préciser au moins une priorité ou un composant")
    entete, doc = _lire(liaison)
    n = 0
    for d in doc.get("dci") or []:
        for c in d.get("composants") or []:
            if not _par_claude(c) or c.get("choix") in (None, ""):
                continue
            if (priorites and priorite(c) in priorites) or (composants and c["texte"] in composants):
                c.update(par=par.strip(), le=le, statut="valide")
                n += 1
    if not simulation:
        Path(liaison).write_text(entete + yaml.safe_dump(doc, allow_unicode=True, sort_keys=False, width=200),
                                 encoding="utf-8")
    return n
