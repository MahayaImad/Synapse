"""Liaison à la nomenclature : la reconnaissance de Synapse (synapse_admin.lecture, la même que dans l'app) propose
des présentations réelles (marque) ou des groupes d'équivalents (DCI : même code DCI, dosage et forme) ; le modèle
choisit l'une d'elles ou répond « incertain » (jamais une proposition hors de la liste)."""
from __future__ import annotations

from dataclasses import dataclass

from synapse_admin.lecture import (
    IndexNomenclature,
    LigneReconnue,
    Proposition,
    TypeNom,
    reconnaitre,
)

from .schema import LigneLue


@dataclass
class Liaison:
    reconnue: LigneReconnue | None
    choisie: Proposition | None  # None = incertain
    raison: str
    hors_liste: bool = False  # le modèle a répondu une référence inexistante (comptée comme incertain)
    erreur: str | None = None
    secondes: float = 0.0

    @property
    def propositions(self) -> list[Proposition]:
        return self.reconnue.propositions if self.reconnue else []

    @property
    def accord(self) -> bool:
        """Le choix du modèle est aussi la première proposition des règles."""
        return bool(self.choisie is not None and self.propositions and self.choisie is self.propositions[0])


def requete(ligne: LigneLue) -> str:
    return " ".join(x for x in (ligne.nom_lu, ligne.dosage_lu, ligne.forme_lue) if x)


def candidats(index: IndexNomenclature, ligne: LigneLue) -> LigneReconnue | None:
    """Reconnaissance de la ligne lue ; la posologie lue (« 1 sachet ») peut préciser la forme."""
    if not ligne.nom_lu or ligne.lisibilite == "illisible":
        return None
    return reconnaitre(requete(ligne), index, suite=ligne.posologie.unite or "")


def texte_candidats(propositions: list[Proposition]) -> str:
    lignes = []
    for i, p in enumerate(propositions, 1):
        if p.type == TypeNom.dci:
            marques = ", ".join(dict.fromkeys(x.marque for x in p.produits[:4]))
            lignes.append(f"p{i} — DCI {p.nom} | {p.dosage} | {p.forme} | groupe de {len(p.produits)} équivalents "
                          f"({marques}{'…' if len(p.produits) > 4 else ''})")
        else:
            x = p.produits[0]
            lignes.append(f"p{i} — {x.marque} | {x.dosage} | {x.forme} | {x.dci} | {x.statut}")
    return "\n".join(lignes)


def texte_ligne(ligne: LigneLue) -> str:
    p = ligne.posologie
    return (f"texte : {ligne.texte_brut}\nnom lu : {ligne.nom_lu}\ndosage lu : {ligne.dosage_lu}\n"
            f"forme lue : {ligne.forme_lue}\nlisibilité : {ligne.lisibilite}\n"
            f"posologie : {p.dose_par_prise} {p.unite or ''}, {p.frequence or '?'}, {p.duree or '?'}")


def lier(engine, index: IndexNomenclature, ligne: LigneLue) -> Liaison:
    r = candidats(index, ligne)
    if r is None or not r.propositions:
        return Liaison(r, None, "aucun candidat dans la nomenclature")
    choix, secondes, erreur = engine.choose(texte_ligne(ligne), texte_candidats(r.propositions))
    if choix is None:
        return Liaison(r, None, "", erreur=erreur, secondes=secondes)
    ref = choix.choix.strip().lower()
    if ref == "incertain":
        return Liaison(r, None, choix.raison, secondes=secondes)
    if ref.startswith("p") and ref[1:].isdigit() and 1 <= int(ref[1:]) <= len(r.propositions):
        return Liaison(r, r.propositions[int(ref[1:]) - 1], choix.raison, secondes=secondes)
    return Liaison(r, None, choix.raison, hors_liste=True, secondes=secondes)
