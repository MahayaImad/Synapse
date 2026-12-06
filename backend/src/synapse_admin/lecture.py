"""Reconnaissance d'une ligne d'ordonnance dans la nomenclature (règles, aucun modèle).

Portage exact de l'app (`app/lib/lecture/` : normalisation, appariement, index, reconnaissance) : toute
modification se fait des deux côtés, et `app/test/fixtures/lecture_cases.json` (généré ici par
`scripts/make_app_fixtures.py`) garantit la parité. Utilisé par le banc d'essai et, plus tard, par `/v1/lecture`.

Une ligne lue → nom reconnu (marque ou DCI), propositions filtrées par le dosage et la forme écrits, statut
identifiée / à confirmer / incertaine. Une ligne écrite en DCI propose un groupe d'équivalents, jamais une marque.
"""
from __future__ import annotations

import re
import sqlite3
from dataclasses import dataclass, field
from enum import Enum
from pathlib import Path

from .normalize import strip_accents
from .search import STATUS_RANK

# --- Normalisation -----------------------------------------------------------------------------------------------


class FamilleForme(Enum):
    comprime = "comprime"
    gelule = "gelule"
    buvable = "buvable"
    sachet = "sachet"
    suppositoire = "suppositoire"
    injectable = "injectable"
    collyre = "collyre"
    cutane = "cutane"
    nasal = "nasal"
    inhalation = "inhalation"
    ovule = "ovule"
    autre = "autre"


# Mots (débuts de mots) qui désignent une famille, par ordre de priorité
_REGLES: list[tuple[FamilleForme, list[str]]] = [
    (FamilleForme.injectable, ["INJ", "PERF", "SERING", "SOLVANT", "LYOPH", "STYLO"]),
    (FamilleForme.inhalation, ["INHAL", "AEROSOL", "BOUFFEE", "GAZ", "NEBULIS"]),
    (FamilleForme.collyre, ["COLLY", "OPHT"]),
    (FamilleForme.nasal, ["NASAL"]),
    (FamilleForme.suppositoire, ["SUPPO"]),
    (FamilleForme.ovule, ["OVULE"]),
    (FamilleForme.sachet, ["SACH"]),
    (FamilleForme.cutane, ["CREME", "POMMADE", "PDE", "DERM", "PATCH", "EXTERNE", "APPLI", "LOTION", "SHAMP",
                           "EMULSION"]),
    (FamilleForme.buvable, ["BUV", "SIROP", "SP", "SUSP", "GTTE", "GOUTTES BUV", "CUILL", "MES"]),
    (FamilleForme.gelule, ["GELULE", "GELLULE", "GLES", "CAPS", "GELU"]),
    (FamilleForme.comprime, ["COMP", "COMRP", "CP", "CPR", "CPS", "DRG", "DRAGE", "COMPRIM"]),
]
_MOTS_ENTIERS = {"SP", "CP", "CPR", "CPS", "MES", "PDE", "DRG", "GAZ"}
_NON_ALNUM = re.compile(r"[^A-Z0-9]+")
_GEL_ACCENT = re.compile(r"\b[gG][éÉ][lL]\b", re.ASCII)


def _upper(s: str) -> str:
    return s.upper()


def cle_nom(s: str) -> str:
    """Majuscules, sans accents, ponctuation remplacée par des espaces."""
    return _NON_ALNUM.sub(" ", _upper(strip_accents(s))).strip()


def _mots(s: str) -> list[str]:
    return [m for m in cle_nom(s).split(" ") if m]


def _contient(mots: list[str], cle: str) -> bool:
    if " " in cle:
        return cle in " ".join(mots)
    return cle in mots if cle in _MOTS_ENTIERS else any(m.startswith(cle) for m in mots)


def famille_de_forme(libelle: str) -> FamilleForme:
    mots = _mots(libelle)
    for famille, cles in _REGLES:
        if any(_contient(mots, c) for c in cles):
            return famille
    if "GEL" in mots:
        return FamilleForme.cutane
    return FamilleForme.autre


def formes_dans_texte(texte: str) -> set[FamilleForme]:
    mots = _mots(texte)
    formes = {famille for famille, cles in _REGLES if any(_contient(mots, c) for c in cles)}
    if _GEL_ACCENT.search(texte):
        formes.add(FamilleForme.gelule)
    return formes


def forme_compatible(ecrites: set[FamilleForme], forme_produit: str) -> bool:
    famille = famille_de_forme(forme_produit)
    if famille in ecrites:
        return True
    if FamilleForme.sachet in ecrites and famille == FamilleForme.buvable:
        return any(m.startswith(("POUDRE", "PDRE", "GRANUL")) for m in _mots(forme_produit))
    return False


@dataclass(frozen=True)
class Quantite:
    valeur: float
    unite: str

    def egale(self, autre: Quantite) -> bool:
        return autre.unite == self.unite and abs(autre.valeur - self.valeur) <= abs(self.valeur) * 1e-6

    def __str__(self) -> str:  # comme Dart : « 1000.0 MG »
        return f"{self.valeur!r} {self.unite}"


_QUANTITE = re.compile(r"(\d{1,3}(?: \d{3})+|\d+(?:[.,]\d+)?)\s*(MCG|ΜG|µG|UG|MG|GRS?|G|U\.?I\.?|ML|%)(?![A-Z])", re.ASCII)
_FACTEURS = {"MCG": 0.001, "ΜG": 0.001, "µG": 0.001, "UG": 0.001, "MG": 1.0, "G": 1000.0, "GR": 1000.0, "GRS": 1000.0}


def quantites(texte: str) -> list[Quantite]:
    t = _upper(strip_accents(texte))
    out = []
    for m in _QUANTITE.finditer(t):
        v = float(m.group(1).replace(" ", "").replace(",", "."))
        u = m.group(2).replace(".", "")
        f = _FACTEURS.get(u)
        out.append(Quantite(v * f, "MG") if f is not None else Quantite(v, u))
    return out


def _actifs(q: list[Quantite]) -> list[Quantite]:
    return [x for x in q if x.unite in ("MG", "UI")]


def meme_dosage(a: list[Quantite], b: list[Quantite]) -> bool:
    x, y = _actifs(a), _actifs(b)
    if not x or not y or len(x) != len(y):
        return False
    return all(p.egale(q) for p, q in zip(x, y, strict=True))


# --- Appariement des noms ----------------------------------------------------------------------------------------


class TypeNom(Enum):
    marque = "marque"
    dci = "dci"


_CONFUSIONS = [("0", "O"), ("1", "I"), ("L", "I"), ("|", "I"), ("5", "S"), ("8", "B")]
_CONFUSIONS_DOUBLES = [("RN", "M"), ("VV", "W"), ("CI", "D")]


def cle_lecture(cle: str) -> str:
    s = cle.replace(" ", "")
    for a, b in _CONFUSIONS + _CONFUSIONS_DOUBLES:
        s = s.replace(a, b)
    return s


@dataclass
class NomConnu:
    affiche: str
    type: TypeNom
    cle: str = field(init=False)
    lecture: str = field(init=False)

    def __post_init__(self):
        self.cle = cle_nom(self.affiche)
        self.lecture = cle_lecture(self.cle)

    @property
    def nb_mots(self) -> int:
        return len(self.cle.split(" "))

    @property
    def longueur(self) -> int:
        return len(self.cle.replace(" ", ""))

    @property
    def mots_tries(self) -> str:
        return " ".join(sorted(self.cle.split(" ")))


@dataclass
class Correspondance:
    nom: NomConnu
    debut: int
    fin: int
    score: float
    exact: bool

    @property
    def nb_mots(self) -> int:
        return self.fin - self.debut


ABREVIATIONS = {"AMOX": "AMOXICILLINE", "AMOXI": "AMOXICILLINE", "PARACET": "PARACETAMOL", "AUGM": "AUGMENTIN",
                "DOLI": "DOLIPRANE", "IBU": "IBUPROFENE", "METRO": "METRONIDAZOLE", "CIPRO": "CIPROFLOXACINE"}

MOTS_COURANTS = {
    "MATIN", "MIDI", "SOIR", "NUIT", "JOUR", "JOURS", "FOIS", "PAR", "PENDANT", "DURANT", "AVANT", "APRES", "REPAS",
    "ET", "OU", "LE", "LA", "LES", "DE", "DU", "DES", "AU", "AUX", "EN", "UN", "UNE", "SI", "BESOIN", "CAS",
    "COMPRIME", "COMPRIMES", "GELULE", "GELULES", "SACHET", "SACHETS", "CUILLERE", "CUILLERES", "MESURE", "GOUTTE",
    "GOUTTES", "AMPOULE", "AMPOULES", "SUPPOSITOIRE", "SIROP", "BOITE", "BOITES", "FLACON", "TUBE", "QSP", "MOIS",
    "SEMAINE", "SEMAINES", "ANS", "AGE", "POIDS", "KG", "DOCTEUR", "DR", "MEDECIN", "PATIENT", "PATIENTE", "NOM",
    "PRENOM", "DATE", "ORDONNANCE", "ADRESSE", "TEL", "MME", "MLLE", "MR", "ENFANT", "RENOUVELER", "PRISE", "PRISES",
}


def distance(a: str, b: str, maxi: int) -> int:
    """Distance d'édition (insertion, suppression, substitution, inversion), arrêtée au-delà de maxi."""
    if abs(len(a) - len(b)) > maxi:
        return maxi + 1
    prec2 = [0] * (len(b) + 1)
    prec = list(range(len(b) + 1))
    for i in range(1, len(a) + 1):
        cour = [0] * (len(b) + 1)
        cour[0] = i
        mini = cour[0]
        for j in range(1, len(b) + 1):
            cout = 0 if a[i - 1] == b[j - 1] else 1
            v = min(prec[j] + 1, cour[j - 1] + 1, prec[j - 1] + cout)
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                v = min(v, prec2[j - 2] + 1)
            cour[j] = v
            mini = min(mini, v)
        if mini > maxi:
            return maxi + 1
        prec2, prec = prec, cour
    return prec[len(b)]


def tolerance_de(longueur: int) -> int:
    return 0 if longueur <= 4 else 1 if longueur <= 7 else 2


class IndexNoms:
    def __init__(self, noms):
        self.tous: list[NomConnu] = []
        self._par_cle: dict[str, list[NomConnu]] = {}
        self._par_mots_tries: dict[str, list[NomConnu]] = {}
        self._par_debut: dict[str, list[NomConnu]] = {}
        self._par_debut_de_nom: dict[str, list[NomConnu]] = {}
        vus = set()
        for n in noms:
            if not n.cle or (n.cle, n.type) in vus:
                continue
            vus.add((n.cle, n.type))
            self.tous.append(n)
            self._par_cle.setdefault(n.cle, []).append(n)
            if n.nb_mots > 1:
                self._par_mots_tries.setdefault(n.mots_tries, []).append(n)
                mots = n.cle.split(" ")
                for k in range(1, len(mots)):
                    self._par_debut_de_nom.setdefault(" ".join(mots[:k]), []).append(n)
            if n.lecture:
                self._par_debut.setdefault(f"{n.lecture[0]}{len(n.lecture)}", []).append(n)

    def exacts(self, cle: str) -> list[NomConnu]:
        return self._par_cle.get(cle, [])

    def dans_un_autre_ordre(self, mots_tries: str) -> list[NomConnu]:
        return self._par_mots_tries.get(mots_tries, [])

    def commencant_par(self, mots: str) -> list[NomConnu]:
        return self._par_debut_de_nom.get(mots, [])

    def proches(self, lecture: str, tolerance: int):
        if not lecture:
            return
        for long in range(len(lecture) - tolerance, len(lecture) + tolerance + 1):
            yield from self._par_debut.get(f"{lecture[0]}{long}", [])


_MAX_MOTS_NOM = 5
_CHIFFRES = re.compile(r"^\d+$", re.ASCII)


def _rang(c: Correspondance) -> float:
    return c.score + 0.02 * (c.nb_mots - 1)


def correspondances(ligne: str, index: IndexNoms) -> list[Correspondance]:
    """Toutes les correspondances de la ligne, de la meilleure à la moins bonne (une par nom)."""
    mots = [m for m in cle_nom(ligne).split(" ") if m]
    contexte = bool(quantites(ligne)) or bool(formes_dans_texte(ligne))
    trouvees: dict[tuple[str, TypeNom], Correspondance] = {}

    def garder(c: Correspondance):
        k = (c.nom.cle, c.nom.type)
        avant = trouvees.get(k)
        if avant is None or _rang(c) > _rang(avant):
            trouvees[k] = c

    for i in range(len(mots)):
        if _CHIFFRES.match(mots[i]):
            continue
        for n in range(1, _MAX_MOTS_NOM + 1):
            if i + n > len(mots):
                break
            fenetre = mots[i:i + n]
            if n == 1 and fenetre[0] in MOTS_COURANTS:
                continue
            cle = " ".join(fenetre)
            for nom in index.exacts(cle):
                if nom.longueur <= 4 and not contexte:
                    continue
                garder(Correspondance(nom, i, i + n, 1.0, True))
            if n > 1:
                tries = " ".join(sorted(m for m in fenetre if m not in ("ET", "PLUS")))
                for nom in index.dans_un_autre_ordre(tries):
                    garder(Correspondance(nom, i, i + n, 0.99, False))
            if len(cle.replace(" ", "")) >= 5:
                for nom in index.commencant_par(cle):
                    if nom.type == TypeNom.marque:
                        garder(Correspondance(nom, i, i + n, 0.9, False))
            if n == 1:
                complet = ABREVIATIONS.get(cle)
                if complet is not None:
                    for nom in index.exacts(complet):
                        garder(Correspondance(nom, i, i + 1, 0.8, False))
            lecture = cle_lecture(cle)
            tol = tolerance_de(len(lecture))
            if tol == 0 and len(lecture) <= 4:
                continue
            for nom in index.proches(lecture, tol):
                if nom.longueur <= 4 or nom.cle == cle:
                    continue
                t = tolerance_de(len(nom.lecture))
                d = 0 if nom.lecture == lecture else distance(lecture, nom.lecture, t)
                if d > t:
                    continue
                garder(Correspondance(nom, i, i + n, 0.95 if d == 0 else 1 - d / len(nom.lecture), False))
    # Tri stable : à rang égal, l'ordre de découverte (même règle que l'app)
    return sorted(trouvees.values(), key=lambda c: -_rang(c))


# --- Index de la nomenclature ------------------------------------------------------------------------------------

SELS = {
    "CHLORHYDRATE", "DICHLORHYDRATE", "BROMHYDRATE", "BESILATE", "MALEATE", "FUMARATE", "HEMIFUMARATE", "SUCCINATE",
    "TARTRATE", "CITRATE", "ACETATE", "MESILATE", "MESYLATE", "SULFATE", "PHOSPHATE", "NITRATE", "LACTATE",
    "GLUCONATE", "SODIQUE", "POTASSIQUE", "CALCIQUE", "MAGNESIEN", "MAGNESIUM", "MONOHYDRATE", "DIHYDRATE",
    "TRIHYDRATE", "SESQUIHYDRATE", "ANHYDRE", "BASE", "HYDROCHLORIDE", "S", "F", "DE", "D",
}


def dci_sans_sel(dci: str) -> str:
    parties = []
    for substance in dci.split("/"):
        mots = [m for m in cle_nom(substance).split(" ") if m]
        reste = [m for m in mots if m not in SELS]
        parties.append(" ".join(reste or mots))
    return " ".join(p for p in parties if p)


def cle_dosage(dosage: str) -> str:
    q = _actifs(quantites(dosage))
    return "+".join(str(x) for x in q) if q else cle_nom(dosage)


@dataclass(frozen=True)
class Produit:
    id: str
    marque: str
    dci: str
    code_dci: str
    forme: str
    dosage: str
    conditionnement: str
    statut: str

    @property
    def rang(self) -> int:
        return STATUS_RANK[self.statut]


class IndexNomenclature:
    def __init__(self, produits):
        noms = []
        self._par_marque: dict[str, list[Produit]] = {}
        self._par_dci: dict[str, list[Produit]] = {}
        for p in produits:
            marque = cle_nom(p.marque)
            if marque:
                self._par_marque.setdefault(marque, []).append(p)
                noms.append(NomConnu(p.marque, TypeNom.marque))
            for variante in dict.fromkeys([cle_nom(p.dci), dci_sans_sel(p.dci)]):
                if not variante:
                    continue
                self._par_dci.setdefault(variante, []).append(p)
                noms.append(NomConnu(variante, TypeNom.dci))
        self.noms = IndexNoms(noms)

    @classmethod
    def depuis(cls, db: Path) -> IndexNomenclature:
        c = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
        try:
            lignes = c.execute("SELECT id, marque, dci, code_dci, forme, dosage, conditionnement, statut FROM produit "
                               "ORDER BY rowid").fetchall()
        finally:
            c.close()
        return cls(Produit(*r) for r in lignes)

    def produits(self, nom: NomConnu) -> list[Produit]:
        return (self._par_marque if nom.type == TypeNom.marque else self._par_dci).get(nom.cle, [])


# --- Reconnaissance d'une ligne ----------------------------------------------------------------------------------


class StatutLigne(Enum):
    identifiee = "identifiee"
    a_confirmer = "aConfirmer"
    incertaine = "incertaine"


@dataclass
class Proposition:
    type: TypeNom
    nom: str
    produits: list[Produit]

    @property
    def dosage(self) -> str:
        return self.produits[0].dosage

    @property
    def forme(self) -> str:
        return self.produits[0].forme


@dataclass
class LigneReconnue:
    texte: str
    statut: StatutLigne
    nom: Correspondance | None = None
    propositions: list[Proposition] = field(default_factory=list)
    dosage_incoherent: bool = False
    forme_incoherente: bool = False

    @property
    def type(self) -> TypeNom | None:
        return self.nom.nom.type if self.nom else None

    @property
    def produit(self) -> Produit | None:
        """Produit exact, seulement pour une marque identifiée ; une DCI laisse le choix au pharmacien."""
        if self.statut == StatutLigne.identifiee and self.type == TypeNom.marque:
            return self.propositions[0].produits[0]
        return None


_MAX_PROPOSITIONS = 8
_NOMBRE = re.compile(r"^\d+(?:[.,]\d+)?$", re.ASCII)
_PRISES = {"FOIS", "X", "PAR", "DOSE", "DOSES", "PRISE", "PRISES"}


def _nombre_apres_nom(texte: str, c: Correspondance) -> Quantite | None:
    mots = [m for m in cle_nom(texte).split(" ") if m]
    if c.fin >= len(mots) or not _NOMBRE.match(mots[c.fin]):
        return None
    suite = mots[c.fin + 1] if c.fin + 1 < len(mots) else ""
    if formes_dans_texte(suite) or suite in _PRISES:
        return None
    return Quantite(float(mots[c.fin]), "MG")


def _trier(ps: list[Produit]) -> list[Produit]:
    return sorted(ps, key=lambda p: p.rang)


def _propositions(texte: str, c: Correspondance, index: IndexNomenclature, suite: str):
    groupes: dict[str, list[Produit]] = {}
    for p in index.produits(c.nom):
        cle = (f"{cle_dosage(p.dosage)}|{cle_nom(p.forme)}" if c.nom.type == TypeNom.marque
               else f"{p.code_dci}|{cle_dosage(p.dosage)}|{famille_de_forme(p.forme).value}")
        groupes.setdefault(cle, []).append(p)
    liste = [Proposition(c.nom.type, c.nom.affiche, _trier(g)) for g in groupes.values()]
    dosage_incoherent = forme_incoherente = False
    dosage = _actifs(quantites(texte))
    if dosage:
        ok = [p for p in liste if meme_dosage(quantites(p.dosage), dosage)]
        if ok:
            liste = ok
        else:
            dosage_incoherent = True
    elif (n := _nombre_apres_nom(texte, c)) is not None:
        ok = [p for p in liste if meme_dosage(quantites(p.dosage), [n])]
        if ok:
            liste = ok
    formes = formes_dans_texte(f"{texte} {suite}")
    if formes:
        ok = [p for p in liste if forme_compatible(formes, p.forme)]
        if ok:
            liste = ok
        else:
            forme_incoherente = True
    liste.sort(key=lambda p: p.produits[0].rang)
    return liste, dosage_incoherent, forme_incoherente


def _contenu(petit: Correspondance, grand: Correspondance) -> bool:
    return petit.debut >= grand.debut and petit.fin <= grand.fin and petit.nb_mots < grand.nb_mots


def reconnaitre(texte: str, index: IndexNomenclature, suite: str = "") -> LigneReconnue:
    """`suite` : posologie lue sous la ligne, qui peut préciser la forme."""
    toutes = correspondances(texte, index.noms)
    if not toutes:
        return LigneReconnue(texte, StatutLigne.incertaine)
    meilleure = toutes[0]
    rivales = [c for c in toutes[1:]
               if c.nom.cle != meilleure.nom.cle and not _contenu(c, meilleure) and meilleure.score - c.score < 0.03]
    props, dosage_incoherent, forme_incoherente = _propositions(texte, meilleure, index, suite)
    propositions = (props + [p for c in rivales for p in _propositions(texte, c, index, suite)[0]])[:_MAX_PROPOSITIONS]
    sure = meilleure.score >= 0.95 and not rivales and not dosage_incoherent and not forme_incoherente
    return LigneReconnue(
        texte=texte,
        statut=StatutLigne.identifiee if sure and len(props) == 1 else StatutLigne.a_confirmer,
        nom=meilleure,
        propositions=propositions,
        dosage_incoherent=dosage_incoherent,
        forme_incoherente=forme_incoherente,
    )
