"""API Synapse : clé, recherche, fiche, analyse (mini-base VIDAL factice, aucune donnée VIDAL)."""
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
