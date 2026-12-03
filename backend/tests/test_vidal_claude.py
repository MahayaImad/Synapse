"""Choix des passages par Claude : garde-fous déterministes (faux client, aucun appel réel, aucun contenu VIDAL)."""
import json
from types import SimpleNamespace

import anthropic
import httpx2
import pytest

from synapse_admin.vidal_claude import SelecteurClaude, liaison_refusee
from synapse_admin.vidal_recherche import Trouve

PASSAGES = [
    Trouve(11, 6, "prla", "Grossesse et allaitement", "Allaitement : Précaution", "II", 0.1),
    Trouve(12, 6, "dos", "Posologie > Adulte", "1 comprimé 2 fois par jour", None, 0.1),
    Trouve(13, 6, "ade", "Effets indésirables > SYSTÈME DIGESTIF", "Fréquence inconnue : Hoquet", None, 0.1),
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


def test_choix_valide_et_requete():
    c = FauxClient({"passages": [2, 0], "liaison": "La rubrique Grossesse et allaitement de ZECLAR répond.", "incertain": False})
    r = selecteur(c).choisir("peut-on allaiter ?", PASSAGES, MARQUES)
    assert [p.id for p in r.passages] == [13, 11] and r.liaison == "La rubrique Grossesse et allaitement de ZECLAR répond."
    assert r.selection == "claude"
    kw = c.appels[0]
    assert kw["model"] == "claude-opus-5-5"
    assert kw["output_config"]["format"]["type"] == "json_schema"
    assert kw["fallbacks"] == "default" and "server-side-fallback-2026-07-01" in kw["betas"]
    envoye = json.dumps(kw["messages"], ensure_ascii=False)
    assert "peut-on allaiter ?" in envoye and "1 comprimé 2 fois par jour" in envoye and "ZECLAR" in envoye
    assert "[0]" in envoye and "[2]" in envoye                    # passages numérotés


def test_indices_inconnus_ou_doublons_ignores():
    c = FauxClient({"passages": [1, 7, 1, -1], "liaison": "", "incertain": False})
    r = selecteur(c).choisir("posologie ?", PASSAGES, MARQUES)
    assert [p.id for p in r.passages] == [12] and r.liaison is None


def test_incertain_selon_claude():
    c = FauxClient({"passages": [], "liaison": "", "incertain": True})
    r = selecteur(c).choisir("et la couleur ?", PASSAGES, MARQUES)
    assert r.passages == [] and r.selection == "claude"


@pytest.mark.parametrize("liaison", [
    "Prendre 2 comprimés par jour.",                 # chiffre
    "La posologie est de un comprimé par jour.",     # posologie
    "Dose maximale : cinq cents mg.",                # unité
    "Ce médicament est contre-indiqué ici.",         # gravité
    "L'association est déconseillée.",
    "Il peut être pris sans risque pendant l'allaitement.",   # affirmation de sécurité
    "Compatible avec l'allaitement.",
    "Préférer le DOLIPRANE dans ce cas.",            # produit absent des passages
    "x" * 301,                                       # trop long
])
def test_liaison_dangereuse_retiree_extraits_gardes(liaison):
    assert liaison_refusee(liaison, PASSAGES, MARQUES)
    c = FauxClient({"passages": [0], "liaison": liaison, "incertain": False})
    r = selecteur(c).choisir("allaitement ?", PASSAGES, MARQUES)
    assert [p.id for p in r.passages] == [11] and r.liaison is None


def test_liaison_acceptable():
    assert not liaison_refusee("La fiche de ZECLAR aborde l'allaitement dans la rubrique Grossesse et allaitement.",
                               PASSAGES, MARQUES)


@pytest.mark.parametrize("client", [
    FauxClient("pas du json"),
    FauxClient({"passages": "0"}),
    FauxClient({"passages": [0], "liaison": "ok", "incertain": False}, stop="refusal"),
    FauxClient({"passages": [0], "liaison": "ok", "incertain": False}, stop="max_tokens"),
    FauxClient(erreur=anthropic.APITimeoutError(request=httpx2.Request("POST", "https://api.anthropic.com/v1/messages"))),
    FauxClient(erreur=anthropic.APIConnectionError(request=httpx2.Request("POST", "https://api.anthropic.com/v1/messages"))),
])
def test_panne_ou_reponse_invalide_repli_recherche(client):
    r = selecteur(client).choisir("allaitement ?", PASSAGES, MARQUES)
    assert r.selection == "recherche" and r.passages == PASSAGES and r.liaison is None


def test_aucun_passage_pas_d_appel():
    c = FauxClient({"passages": [], "liaison": "", "incertain": True})
    r = selecteur(c).choisir("allaitement ?", [], MARQUES)
    assert r.passages == [] and c.appels == [] and r.selection == "recherche"


def test_titre_de_rubrique_permis_mais_pas_ailleurs():
    p = [Trouve(14, 6, "prec", "Mises en garde et précautions d'emploi > Rein", "Surveiller la fonction rénale", None, 0.1)]
    assert not liaison_refusee("Voir la rubrique Mises en garde et précautions d'emploi de ZECLAR.", p, MARQUES)
    assert liaison_refusee("Par précaution, surveiller le rein.", p, MARQUES)
