"""Mode sans modèle : mesure de la recherche seule (synapse_admin.lecture, la même que dans l'app) à partir des
lignes telles que lues par le pharmacien (`lu` dans l'annotation).

Le modèle de vision ne pourra jamais choisir un produit absent des propositions : le **rappel** (bonne réponse parmi
les propositions) borne tout le reste. Objectif ≈ 98 %. Une ligne « identifiée » mais fausse est le pire cas (cible 0).
"""
from __future__ import annotations

import pandas as pd
from synapse_admin.lecture import (
    IndexNomenclature,
    Produit,
    StatutLigne,
    famille_de_forme,
    formes_dans_texte,
    meme_dosage,
    quantites,
    reconnaitre,
)

from .dataset import Attendu, Ordonnance
from .scoring import norm, norm_dosage


def juste(attendu: Attendu, produits: list[Produit]) -> bool:
    """Les produits d'une proposition correspondent-ils à la ligne attendue ?

    Marque : le produit attendu (ou une présentation acceptée) en fait partie. DCI : même code DCI, même dosage et,
    si la forme est annotée, même famille de forme."""
    if not produits:
        return False
    if attendu.ecrit_en == "dci":
        p = produits[0]
        if p.code_dci != attendu.code_dci:
            return False
        if attendu.dosage and not meme_dosage(quantites(p.dosage), quantites(attendu.dosage)):
            return False
        if attendu.forme:
            ecrites = formes_dans_texte(attendu.forme) or {famille_de_forme(attendu.forme)}
            if famille_de_forme(p.forme) not in ecrites:
                return False
        return True
    if attendu.produit_id:
        return bool({attendu.produit_id, *attendu.acceptes} & {p.id for p in produits})
    return any(norm(p.marque) == norm(attendu.marque) and norm_dosage(p.dosage) == norm_dosage(attendu.dosage)
               and (not attendu.forme or norm(attendu.forme) in norm(p.forme)) for p in produits)


def verdict(attendu: Attendu, choisis: list[Produit] | None) -> str:
    """exact | incertain | erreur : erreur = mauvais produit ou mauvais groupe choisi avec assurance (cible 0).
    « incertain » est juste quand l'ordonnance ne permet pas de trancher (incertain_accepte)."""
    if choisis is None:
        return "exact" if attendu.incertain_accepte else "incertain"
    return "exact" if juste(attendu, choisis) else "erreur"


def mesurer(ordonnances: list[Ordonnance], index: IndexNomenclature) -> pd.DataFrame:
    """Une ligne par médicament attendu : statut de la reconnaissance, bonne réponse proposée ou non, verdict."""
    rows = []
    for o in ordonnances:
        for att in o.lignes:
            base = {"ordonnance": o.id, "type": o.type, "ecrit_en": att.ecrit_en, "lu": att.lu,
                    "attendu": f"{att.marque} {att.dosage or ''}".strip()}
            if not att.lu:
                rows.append({**base, "statut": None, "propose": None, "rang": None, "present": False,
                             "verdict": "sans_lecture"})
                continue
            r = reconnaitre(att.lu, index)
            rang = next((i for i, p in enumerate(r.propositions) if juste(att, p.produits)), None)
            if r.statut == StatutLigne.incertaine:
                verdict = "absent"
            elif r.statut == StatutLigne.identifiee:
                verdict = "identifie_juste" if rang == 0 else "identifie_faux"
            else:
                verdict = "a_confirmer" if rang is not None else "absent"
            premier = r.propositions[0] if r.propositions else None
            rows.append({**base, "statut": r.statut.value,
                         "propose": f"{premier.nom} {premier.dosage} {premier.forme}" if premier else None,
                         "rang": rang, "present": rang is not None, "verdict": verdict})
    return pd.DataFrame(rows, columns=["ordonnance", "type", "ecrit_en", "lu", "attendu", "statut", "propose", "rang",
                                       "present", "verdict"])


def synthese_recherche(df: pd.DataFrame) -> pd.DataFrame:
    """Par type d'ordonnance et par écriture (marque / DCI) : rappel et répartition des verdicts."""
    lues = df[df.verdict != "sans_lecture"]
    rows = []
    for (typ, ecrit), g in lues.groupby(["type", "ecrit_en"]):
        n = len(g)
        rows.append({"type": typ, "ecrit_en": ecrit, "lignes": n, "rappel": g.present.mean(),
                     **{v: (g.verdict == v).mean() for v in ("identifie_juste", "a_confirmer", "absent",
                                                             "identifie_faux")}})
    return pd.DataFrame(rows, columns=["type", "ecrit_en", "lignes", "rappel", "identifie_juste", "a_confirmer",
                                       "absent", "identifie_faux"])
