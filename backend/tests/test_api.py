"""API Synapse : clé, recherche, fiche, analyse (mini-base VIDAL factice, aucune donnée VIDAL)."""
import json
import sqlite3
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from synapse_admin.vidal_analyse import publier
from synapse_api.app import creer_app
from synapse_api.config import Config, ConfigInvalide, lire_config
from test_vidal_analyse import liaison_yaml, nomenclature_db, vidal_db

APP_DB = Path(__file__).resolve().parents[2] / "app/assets/nomenclature/nomenclature.sqlite"
CLE = {"X-Cle-API": "secret-de-test"}


@pytest.fixture
def client(tmp_path):
    nomenclature = nomenclature_db(tmp_path / "n.sqlite")
    analyse = tmp_path / "analyse.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature, liaison_yaml(tmp_path / "l.yaml"), None, analyse)
    return TestClient(creer_app(Config(nomenclature=nomenclature, analyse=analyse, cles=("secret-de-test",))))


def test_sante_sans_cle(client):
    assert client.get("/v1/sante").json() == {"statut": "ok"}


@pytest.mark.parametrize("entetes", [{}, {"X-Cle-API": "mauvaise"}])
def test_cle_obligatoire(client, entetes):
    r = client.post("/v1/analyse", json={"produits": ["p2", "p3"]}, headers=entetes)
    assert r.status_code == 401
    assert client.get("/v1/version", headers=entetes).status_code == 401


def test_version(client):
    v = client.get("/v1/version", headers=CLE).json()
    assert v["nomenclature"] == "2026-08" and v["vidal"] == {"date": "Novembre 2026", "livraison": "999"}


def test_analyse(client):
    r = client.post("/v1/analyse", json={"produits": ["p2", "p3", "p8", "zzz"]}, headers=CLE)
    assert r.status_code == 200
    d = r.json()
    assert len(d["alertes"]) == 1
    al = d["alertes"][0]
    assert al["gravite"] == 30 and al["libelle"] == "association déconseillée"
    assert {al["produit_a"]["id"], al["produit_b"]["id"]} == {"p2", "p3"}
    assert {al["produit_a"]["marque"], al["produit_b"]["marque"]} == {"COUMADINE", "ZECLAR"}
    assert "VIDAL Novembre 2026" in al["source"] and al["liaison_a_verifier"] is False
    assert [n["id"] for n in d["non_verifiables"]] == ["p8"]
    assert d["inconnus"] == ["zzz"]
    assert "décision reste au pharmacien" in d["avertissement"]


@pytest.mark.parametrize("produits", [["p2"], [f"p{i}" for i in range(31)]])
def test_analyse_limites(client, produits):
    assert client.post("/v1/analyse", json={"produits": produits}, headers=CLE).status_code == 422


def test_fiche_produit(client):
    d = client.get("/v1/produits/p9", headers=CLE).json()
    assert d["marque"] == "DOLONIM" and d["couverture"] == "partiel" and d["non_couverts"] == ["NIMESULIDE"]
    assert client.get("/v1/produits/inconnu", headers=CLE).status_code == 404


@pytest.mark.skipif(not APP_DB.exists(), reason="nomenclature de l'app absente")
def test_recherche(tmp_path):
    analyse = tmp_path / "analyse.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"), liaison_yaml(tmp_path / "l.yaml"),
            None, analyse)
    c = TestClient(creer_app(Config(nomenclature=APP_DB, analyse=analyse, cles=("k",))))
    r = c.get("/v1/produits", params={"q": "doliprane", "limite": 5}, headers={"X-Cle-API": "k"})
    assert r.status_code == 200
    hits = r.json()
    assert 0 < len(hits) <= 5 and all("DOLIPRANE" in h["marque"] for h in hits)
    assert set(hits[0]) >= {"id", "marque", "dci", "dosage", "forme", "statut"}


def test_config_refuse_sans_cle(monkeypatch, tmp_path):
    monkeypatch.setenv("SYNAPSE_NOMENCLATURE", str(tmp_path / "n"))
    monkeypatch.setenv("SYNAPSE_ANALYSE", str(tmp_path / "a"))
    monkeypatch.delenv("SYNAPSE_API_CLES", raising=False)
    monkeypatch.delenv("SYNAPSE_API_SANS_CLE", raising=False)
    with pytest.raises(ConfigInvalide):
        lire_config()
    monkeypatch.setenv("SYNAPSE_API_CLES", "a, b")
    assert lire_config().cles == ("a", "b")


@pytest.fixture
def client_fiches(tmp_path):
    from synapse_admin.vidal_fiches import publier_fiches
    from test_vidal_fiches import _dossier
    nomenclature = nomenclature_db(tmp_path / "n.sqlite")
    analyse = tmp_path / "analyse.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature, liaison_yaml(tmp_path / "l.yaml"), None, analyse)
    fiches = tmp_path / "fiches.sqlite"
    publier_fiches(_dossier(tmp_path, (11,)), fiches, {"date": "Novembre 2026", "livraison": "999"})
    return TestClient(creer_app(Config(nomenclature=nomenclature, analyse=analyse, cles=("secret-de-test",),
                                       fiches=fiches)))


def test_fiches_vidal_d_un_produit(client_fiches):
    # NOFEB (p17) est lié aux groupes 11 et 16 ; seule la fiche 11 existe
    r = client_fiches.get("/v1/produits/p17/vidal", headers=CLE)
    assert r.status_code == 200
    d = r.json()
    assert d["source"] == "© VIDAL, livraison 999 (Novembre 2026)"
    assert [f["groupe"] for f in d["fiches"]] == [11] and d["sans_fiche"] == [16]
    f = d["fiches"][0]
    assert f["citation"] == "© VIDAL — fiche VMP 11, révision du 04/05/2022"
    assert f["titre"] == "FICTIVOL cinq cents milligrammes cp" and f["vigilance"] == "Soyez prudent"
    con = next(r for r in f["rubriques"] if r["code"] == "con")
    assert con["blocs"][1] == {"type": "element", "texte": "Enfant de moins de 6 ans", "niveau": "X"}
    assert "décision reste au pharmacien" in d["avertissement"]


def test_fiches_vidal_produit_sans_groupe_ou_inconnu(client_fiches):
    d = client_fiches.get("/v1/produits/p8/vidal", headers=CLE).json()
    assert d["fiches"] == [] and d["sans_fiche"] == []
    assert client_fiches.get("/v1/produits/zzz/vidal", headers=CLE).status_code == 404
    assert client_fiches.get("/v1/produits/p17/vidal").status_code == 401


def test_fiches_vidal_non_installees(client):
    assert client.get("/v1/produits/p17/vidal", headers=CLE).status_code == 503


def test_config_fiches_facultatives(monkeypatch, tmp_path):
    monkeypatch.setenv("SYNAPSE_NOMENCLATURE", str(tmp_path / "n"))
    monkeypatch.setenv("SYNAPSE_ANALYSE", str(tmp_path / "a"))
    monkeypatch.setenv("SYNAPSE_API_CLES", "k")
    monkeypatch.delenv("SYNAPSE_FICHES", raising=False)
    assert lire_config().fiches is None
    monkeypatch.setenv("SYNAPSE_FICHES", str(tmp_path / "f"))
    assert lire_config().fiches == tmp_path / "f"


@pytest.fixture
def client_question(tmp_path_factory):
    tmp_path = tmp_path_factory.mktemp("question")
    from synapse_admin.vidal_fiches import publier_fiches
    from synapse_admin.vidal_recherche import calculer_vecteurs
    from test_vidal_fiches import _dossier
    from test_vidal_recherche import FauxEncodeur
    nomenclature = nomenclature_db(tmp_path / "n.sqlite")
    analyse = tmp_path / "analyse.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature, liaison_yaml(tmp_path / "l.yaml"), None, analyse)
    fiches = tmp_path / "fiches.sqlite"
    publier_fiches(_dossier(tmp_path, (11, 6)), fiches, {"date": "Novembre 2026", "livraison": "999"})
    calculer_vecteurs(fiches, FauxEncodeur())
    cfg = Config(nomenclature=nomenclature, analyse=analyse, cles=("secret-de-test",), fiches=fiches,
                 embedding_seuil=0.1)
    return TestClient(creer_app(cfg, encodeur=FauxEncodeur()))


def test_question_extraits_cites(client_question):
    # PARALIQ (p11) et NOFEB (p17) partagent le groupe 11 ; ZECLAR (p3) a le groupe 6 ; inconnu ignoré
    r = client_question.post("/v1/question", headers=CLE, json={
        "produits": ["p11", "p17", "p3", "zzz"], "question": "est-ce que ça donne sommeil ?"})
    assert r.status_code == 200
    d = r.json()
    assert d["mode"] == "hybride" and d["incertain"] is False
    e = d["extraits"][0]
    assert e["texte"] == "Risques et mécanismes : Risque fictif de somnolence." and e["niveau"] == "III"
    assert e["rubrique"] == "int" and e["rubrique_titre"] == "Interactions médicamenteuses"
    assert e["citation"].startswith("© VIDAL — fiche VMP ") and e["citation"].endswith("révision du 04/05/2022")
    par_groupe = {x["groupe"]: [p["marque"] for p in x["produits"]] for x in d["extraits"]}
    assert par_groupe[11] == ["PARALIQ", "NOFEB"] and par_groupe[6] == ["ZECLAR"]
    assert all(x["fiche"] == "FICTIVOL cinq cents milligrammes cp" for x in d["extraits"])
    assert d["inconnus"] == ["zzz"] and d["sans_fiche"] == ["p17"]       # NOFEB : groupe 16 sans fiche
    assert d["source"] == "© VIDAL, livraison 999 (Novembre 2026)" and "pharmacien" in d["avertissement"]


def test_question_rien_trouve_incertain(client_question):
    d = client_question.post("/v1/question", headers=CLE,
                             json={"produits": ["p3"], "question": "xyzzy plugh"}).json()
    assert d["incertain"] is True and d["extraits"] == []


@pytest.mark.parametrize("corps", [{"produits": [], "question": "allaitement"},
                                   {"produits": ["p3"], "question": "a"},
                                   {"produits": ["p3"], "question": "x" * 501}])
def test_question_limites(client_question, corps):
    assert client_question.post("/v1/question", headers=CLE, json=corps).status_code == 422


def test_question_cle_et_fiches_obligatoires(client_question, client):
    assert client_question.post("/v1/question", json={"produits": ["p3"], "question": "allaitement"}).status_code == 401
    assert client.post("/v1/question", headers=CLE,
                       json={"produits": ["p3"], "question": "allaitement"}).status_code == 503


def test_question_sans_encodeur_mots_cles(tmp_path):
    from synapse_admin.vidal_fiches import publier_fiches
    from test_vidal_fiches import _dossier
    nomenclature = nomenclature_db(tmp_path / "n2.sqlite")
    analyse = tmp_path / "analyse2.sqlite"
    publier(vidal_db(tmp_path / "v2.db"), nomenclature, liaison_yaml(tmp_path / "l2.yaml"), None, analyse)
    fiches = tmp_path / "f2.sqlite"
    publier_fiches(_dossier(tmp_path, (6,)), fiches, {})
    c = TestClient(creer_app(Config(nomenclature=nomenclature, analyse=analyse, cles=("secret-de-test",), fiches=fiches)))
    d = c.post("/v1/question", headers=CLE, json={"produits": ["p3"], "question": "créatinine"}).json()
    assert d["mode"] == "mots-clés" and d["extraits"][0]["texte"].startswith("Insuffisance rénale")


def test_config_embedding(monkeypatch, tmp_path):
    monkeypatch.setenv("SYNAPSE_NOMENCLATURE", str(tmp_path / "n"))
    monkeypatch.setenv("SYNAPSE_ANALYSE", str(tmp_path / "a"))
    monkeypatch.setenv("SYNAPSE_API_CLES", "k")
    monkeypatch.delenv("SYNAPSE_EMBEDDING_URL", raising=False)
    monkeypatch.delenv("SYNAPSE_EMBEDDING_MODELE", raising=False)
    monkeypatch.delenv("SYNAPSE_EMBEDDING_SEUIL", raising=False)
    c = lire_config()
    assert (c.embedding_url, c.embedding_modele, c.embedding_seuil) == (None, "bge-m3", 0.5)
    monkeypatch.setenv("SYNAPSE_EMBEDDING_URL", "http://127.0.0.1:11434")
    monkeypatch.setenv("SYNAPSE_EMBEDDING_SEUIL", "0.55")
    c = lire_config()
    assert (c.embedding_url, c.embedding_seuil) == ("http://127.0.0.1:11434", 0.55)


def _client_claude(tmp_path, client_llm):
    from synapse_admin.vidal_claude import SelecteurClaude
    from synapse_admin.vidal_fiches import publier_fiches
    from test_vidal_fiches import _dossier
    nomenclature = nomenclature_db(tmp_path / "n3.sqlite")
    analyse = tmp_path / "analyse3.sqlite"
    publier(vidal_db(tmp_path / "v3.db"), nomenclature, liaison_yaml(tmp_path / "l3.yaml"), None, analyse)
    fiches = tmp_path / "f3.sqlite"
    publier_fiches(_dossier(tmp_path, (6,)), fiches, {"date": "Novembre 2026", "livraison": "999"})
    cfg = Config(nomenclature=nomenclature, analyse=analyse, cles=("secret-de-test",), fiches=fiches)
    return TestClient(creer_app(cfg, selecteur=SelecteurClaude(client_llm)))


def test_question_claude_choisit_texte_vidal_exact(tmp_path):
    from test_vidal_claude import FauxClient
    llm = FauxClient({"reponse": [{"texte": "Avec ZECLAR, la clairance de la créatinine < 30 ml/min relève des "
                                            "précautions.", "sources": [0]}], "incertain": False})
    d = _client_claude(tmp_path, llm).post("/v1/question", headers=CLE,
                                           json={"produits": ["p3"], "question": "créatinine rein"}).json()
    assert d["selection"] == "claude" and len(d["extraits"]) == 1 and d["incertain"] is False
    assert d["extraits"][0]["texte"].startswith("Insuffisance rénale")         # texte VIDAL, pas celui de Claude
    assert d["extraits"][0]["citation"].startswith("© VIDAL — fiche VMP 6")
    assert d["reponse"] == [{"texte": "Avec ZECLAR, la clairance de la créatinine < 30 ml/min relève des précautions.",
                              "sources": [0]}]
    envoye = json.dumps(llm.appels[0]["messages"], ensure_ascii=False)
    assert "créatinine rein" in envoye and "p3" not in envoye                   # ni identifiant ni donnée patient


def test_question_claude_aucun_passage_incertain(tmp_path):
    from test_vidal_claude import FauxClient
    llm = FauxClient({"reponse": [], "incertain": True})
    d = _client_claude(tmp_path, llm).post("/v1/question", headers=CLE,
                                           json={"produits": ["p3"], "question": "créatinine"}).json()
    assert d["incertain"] is True and d["extraits"] == [] and d["reponse"] == []


def test_question_claude_en_panne_repli(tmp_path):
    import anthropic
    import httpx2
    from test_vidal_claude import FauxClient
    llm = FauxClient(erreur=anthropic.APITimeoutError(request=httpx2.Request("POST", "https://api.anthropic.com")))
    d = _client_claude(tmp_path, llm).post("/v1/question", headers=CLE,
                                           json={"produits": ["p3"], "question": "créatinine"}).json()
    assert d["selection"] == "recherche" and d["reponse"] == [] and d["extraits"]


def test_question_sans_llm_par_defaut(client_question):
    d = client_question.post("/v1/question", headers=CLE, json={"produits": ["p3"], "question": "sommeil"}).json()
    assert d["selection"] == "recherche" and d["reponse"] == []


def test_fiche_par_groupe(client_question):
    d = client_question.get("/v1/fiches/6", headers=CLE).json()
    assert d["groupe"] == 6 and d["citation"].startswith("© VIDAL — fiche VMP 6")
    assert [r["code"] for r in d["rubriques"]][:2] == ["ind", "dos"]
    prla = next(r for r in d["rubriques"] if r["code"] == "prla")
    assert prla["grossesse"][0] == {"texte": "Grossesse (mois 1 à 3) : Déconseillé", "niveau": "III"}
    assert next(r for r in d["rubriques"] if r["code"] == "ind")["grossesse"] == []
    assert d["source"] == "© VIDAL, livraison 999 (Novembre 2026)"
    assert client_question.get("/v1/fiches/999", headers=CLE).status_code == 404
    assert client_question.get("/v1/fiches/6").status_code == 401


def test_citation_sans_date():
    from synapse_api.app import citation
    assert citation(2988, None) == "© VIDAL — fiche VMP 2988"
    assert citation(6, "2022-05-04") == "© VIDAL — fiche VMP 6, révision du 04/05/2022"


def test_config_llm(monkeypatch, tmp_path):
    monkeypatch.setenv("SYNAPSE_NOMENCLATURE", str(tmp_path / "n"))
    monkeypatch.setenv("SYNAPSE_ANALYSE", str(tmp_path / "a"))
    monkeypatch.setenv("SYNAPSE_API_CLES", "k")
    monkeypatch.delenv("SYNAPSE_LLM", raising=False)
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)
    assert lire_config().llm == "off"
    monkeypatch.setenv("SYNAPSE_LLM", "claude")
    with pytest.raises(ConfigInvalide, match="ANTHROPIC_API_KEY"):
        lire_config()
    monkeypatch.setenv("ANTHROPIC_API_KEY", "factice")
    c = lire_config()
    assert c.llm == "claude" and c.llm_modele == "claude-opus-5-5"
    monkeypatch.setenv("SYNAPSE_LLM", "gpt")
    with pytest.raises(ConfigInvalide):
        lire_config()
