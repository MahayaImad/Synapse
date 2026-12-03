"""Réponse rédigée par Claude : vérification déterministe phrase par phrase (faux client, aucun appel réel,
aucun contenu VIDAL)."""
import json
from types import SimpleNamespace

import anthropic
import httpx2
import pytest

from synapse_admin.vidal_claude import SelecteurClaude, phrase_refusee
from synapse_admin.vidal_recherche import Trouve

PASSAGES = [
    Trouve(11, 6, "prla", "Grossesse et allaitement", "Allaitement : Précaution", "II", 0.1),
    Trouve(12, 6, "dos", "Posologie > Adulte", "1 comprimé 2 fois par jour", None, 0.1),
    Trouve(13, 6, "ade", "Effets indésirables > SYSTÈME DIGESTIF", "Fréquence inconnue : Hoquet", None, 0.1),
    Trouve(14, 6, "prla", "Grossesse et allaitement", "Grossesse (mois 1 à 3) : Déconseillé", "III", 0.1),
]
MARQUES = {6: ["ZECLAR"]}


class FauxClient:
    def __init__(self, reponse=None, erreur=None, stop="end_turn"):
        self.appels = []
        self._reponse, self._erreur, self._stop = reponse, erreur, stop
        self.beta = SimpleNamespace(messages=SimpleNamespace(create=self._create))

    def _create(self, **kw):
        self.appels.append(kw)
        if self._erreur:
            raise self._erreur
        texte = self._reponse if isinstance(self._reponse, str) else json.dumps(self._reponse, ensure_ascii=False)
        return SimpleNamespace(stop_reason=self._stop, content=[SimpleNamespace(type="text", text=texte)])


def selecteur(client):
    return SelecteurClaude(client, modele="claude-opus-5-5")


def rep(*phrases, incertain=False):
    return {"reponse": [{"texte": t, "sources": s} for t, s in phrases], "incertain": incertain}


def test_reponse_valide_passages_cites_renumerotes():
    c = FauxClient(rep(("Avec ZECLAR, la grossesse est déconseillée du mois 1 à 3.", [3]),
                       ("L'allaitement relève d'une précaution.", [0, 3])))
    r = selecteur(c).choisir("grossesse et allaitement ?", PASSAGES, MARQUES)
    assert r.selection == "claude"
    assert [p.id for p in r.passages] == [14, 11]                 # ordre de première citation
    assert [(p.texte, p.sources) for p in r.reponse] == [
        ("Avec ZECLAR, la grossesse est déconseillée du mois 1 à 3.", [0]),
        ("L'allaitement relève d'une précaution.", [1, 0])]
    kw = c.appels[0]
    assert kw["model"] == "claude-opus-5-5" and kw["output_config"]["format"]["type"] == "json_schema"
    assert kw["fallbacks"] == "default" and "server-side-fallback-2026-07-01" in kw["betas"]
    envoye = json.dumps(kw["messages"], ensure_ascii=False)
    assert "grossesse et allaitement ?" in envoye and "1 comprimé 2 fois par jour" in envoye and "ZECLAR" in envoye
    assert "[0]" in envoye and "[3]" in envoye and "niveau VIDAL III" in envoye


def test_dose_recopiee_du_passage_cite_acceptee():
    c = FauxClient(rep(("Chez l'adulte, ZECLAR se prend à raison de 1 comprimé 2 fois par jour.", [1])))
    r = selecteur(c).choisir("posologie ?", PASSAGES, MARQUES)
    assert len(r.reponse) == 1 and [p.id for p in r.passages] == [12]


def test_indices_inconnus_ou_doublons_ignores():
    c = FauxClient(rep(("Le hoquet est un effet indésirable de fréquence inconnue de ZECLAR.", [2, 9, 2, -1])))
    r = selecteur(c).choisir("effets ?", PASSAGES, MARQUES)
    assert [p.id for p in r.passages] == [13] and r.reponse[0].sources == [0]


def test_incertain_selon_claude():
    c = FauxClient(rep(incertain=True))
    r = selecteur(c).choisir("et la couleur ?", PASSAGES, MARQUES)
    assert r.passages == [] and r.reponse == [] and r.selection == "claude"


@pytest.mark.parametrize(("texte", "sources"), [
    ("ZECLAR se prend 3 fois par jour.", [1]),                         # nombre absent du passage
    ("ZECLAR se prend deux fois par jour.", [1]),                      # nombre en lettres
    ("Chez l'adulte : 1 comprimé 2 fois par jour.", [0]),              # dose citée d'un autre passage
    ("L'allaitement est contre-indiqué avec ZECLAR.", [0]),            # gravité absente (Précaution)
    ("L'allaitement est sans risque avec ZECLAR.", [0]),               # formule rassurante
    ("ZECLAR est compatible avec l'allaitement.", [0]),
    ("Aucune précaution n'est nécessaire pendant l'allaitement.", [0]),   # négation d'une gravité
    ("Préférer le DOLIPRANE pendant l'allaitement.", [0]),             # produit absent
    ("Il faut surveiller l'allaitement.", [0]),                        # conduite absente
    ("Allaitement : précaution.", []),                                 # sans source
    ("x" * 401, [0]),                                                  # trop long
])
def test_phrase_hors_regle_reponse_entiere_retiree(texte, sources):
    cites = [PASSAGES[i] for i in sources]
    assert phrase_refusee(texte, cites, MARQUES)
    c = FauxClient(rep(("L'allaitement relève d'une précaution avec ZECLAR.", [0]), (texte, sources)))
    r = selecteur(c).choisir("allaitement ?", PASSAGES, MARQUES)
    assert r.reponse == [] and r.selection == "claude" and r.passages[0].id == 11   # extraits cités gardés


@pytest.mark.parametrize(("texte", "sources"), [
    ("Avec ZECLAR, l'allaitement relève d'une précaution.", [0]),
    ("La grossesse est déconseillée du mois 1 à 3 avec ZECLAR.", [3]),
    ("Le hoquet est signalé, de fréquence inconnue.", [2]),
])
def test_phrase_fidele_acceptee(texte, sources):
    assert phrase_refusee(texte, [PASSAGES[i] for i in sources], MARQUES) is None


@pytest.mark.parametrize("client", [
    FauxClient("pas du json"),
    FauxClient({"reponse": "0", "incertain": False}),
    FauxClient({"reponse": [{"texte": "a", "sources": ["0"]}], "incertain": False}),
    FauxClient(rep(("Allaitement : précaution.", [0])), stop="refusal"),
    FauxClient(rep(("Allaitement : précaution.", [0])), stop="max_tokens"),
    FauxClient(erreur=anthropic.APITimeoutError(request=httpx2.Request("POST", "https://api.anthropic.com/v1/messages"))),
    FauxClient(erreur=anthropic.APIConnectionError(request=httpx2.Request("POST", "https://api.anthropic.com/v1/messages"))),
])
def test_panne_ou_reponse_invalide_repli_recherche(client):
    r = selecteur(client).choisir("allaitement ?", PASSAGES, MARQUES)
    assert r.selection == "recherche" and r.passages == PASSAGES and r.reponse == []


def test_aucun_passage_pas_d_appel():
    c = FauxClient(rep(incertain=True))
    r = selecteur(c).choisir("allaitement ?", [], MARQUES)
    assert r.passages == [] and c.appels == [] and r.selection == "recherche"


def test_mots_courants_non_bloquants():
    # « sur » (préposition) et le comparatif « plus » ne sont ni une assurance ni une négation
    assert phrase_refusee("Sur la fiche de ZECLAR, l'allaitement relève d'une précaution.", [PASSAGES[0]], MARQUES) is None
