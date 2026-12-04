"""Effets indésirables par appareil (mini-base FACTICE au schéma VIDAL, aucune donnée VIDAL)."""
import json
import os
import sqlite3
from pathlib import Path

import pytest
import yaml
from test_vidal_analyse import PRODUITS, liaison_yaml, nomenclature_db, vidal_db

from synapse_admin.vidal_analyse import cle_produit, publier
from synapse_admin.vidal_effets import NON_CLASSE, effets

FREQUENCES = [(1, "Exceptionnel", 7), (2, "Fréquent", 2), (3, "Peu fréquent", 3), (4, "Rare", 4), (5, "Très rare", 5),
              (6, "Occasionnel", 10), (7, "Très fréquent", 1), (8, "Cas isolés", 8), (9, "Imputabilité incertaine", 9),
              (10, "Fréquence indéterminée", 6), (11, "Fréquence inconnue", 11)]
EFFETS = [(1, 400, "Hémorragie"), (2, 404, "Nausée"), (3, 404, "Diarrhée"), (4, 402, "Éruption cutanée"),
          (5, None, "Effet sans appareil"), (6, 999, "Effet d'un appareil sans nom")]
LIENS = [  # groupe, effet, fréquence (None : non précisée)
    (5, 1, 2), (5, 2, None),                                  # warfarine
    (6, 2, 7), (6, 3, 2), (6, 4, 3), (6, 6, 4),               # clarithromycine
    (7, 1, 3), (7, 2, 4), (7, 5, None),                       # acide acétylsalicylique 100 mg
    (8, 1, 2), (8, 3, None),                                  # acide acétylsalicylique 1 g
    (15, 2, 3),                                               # spironolactone : groupe non utilisé ci-dessous
]
APPAREILS = {400: "Système cardiovasculaire", 402: "Dermatologie", 404: "Système digestif"}


def avec_effets(path):
    c = sqlite3.connect(path)
    c.executescript("""
        CREATE TABLE frequency (frequencyid INT, name VARCHAR, ranking INT);
        CREATE TABLE sideeffect (sideEffectId INT, apparatusId INT, name VARCHAR);
        CREATE TABLE commonnamegroup_sideeffect (commonnamegroupId INT, sideEffectId INT, frequency INT,
                                                 sideEffectOrder INT);
    """)
    c.executemany("INSERT INTO frequency VALUES (?,?,?)", FREQUENCES)
    c.executemany("INSERT INTO sideeffect VALUES (?,?,?)", EFFETS)
    c.executemany("INSERT INTO commonnamegroup_sideeffect VALUES (?,?,?,NULL)", LIENS)
    c.commit()
    c.close()
    return path


@pytest.fixture
def base(tmp_path):
    # KARDEGIC (p4) relié par décision aux deux groupes d'acide acétylsalicylique (7 et 8)
    p4 = next(p for p in PRODUITS if p[0] == "p4")
    decisions = tmp_path / "decisions.yaml"
    decisions.write_text(yaml.safe_dump({"produits": {cle_produit(p4[3], p4[4], p4[5]): {
        "groupes": [7, 8], "par": "MAHAYA Imad"}}}, allow_unicode=True), encoding="utf-8")
    sortie = tmp_path / "analyse.sqlite"
    resume = publier(avec_effets(vidal_db(tmp_path / "v.db")), nomenclature_db(tmp_path / "n.sqlite"),
                     liaison_yaml(tmp_path / "l.yaml"), decisions, sortie, appareils=APPAREILS)
    return sortie, resume


def _appareil(r, nom):
    return next(a for a in r.appareils if a["nom"] == nom)


def _effet(appareil, nom):
    return next(e for e in appareil["effets"] if e["nom"] == nom)


def test_publication_ne_garde_que_les_groupes_utilises(base):
    sortie, resume = base
    c = sqlite3.connect(sortie)
    utilises = {int(g) for (gs,) in c.execute("SELECT groupes FROM produit") for g in (gs or "").split()}
    groupes = {g for (g,) in c.execute("SELECT DISTINCT groupe FROM groupe_effet")}
    assert groupes and groupes <= utilises
    assert resume["effets"] == c.execute("SELECT count(*) FROM groupe_effet").fetchone()[0]
    assert c.execute("SELECT count(*) FROM frequence").fetchone()[0] == 11


def test_effets_par_appareil_et_produit(base):
    sortie, _ = base
    r = effets(sortie, ["p2", "p3", "p4", "inconnu"])
    assert [p["id"] for p in r.produits] == ["p2", "p3", "p4"]
    assert r.inconnus == ["inconnu"]
    nausee = _effet(_appareil(r, "Système digestif"), "Nausée")
    assert nausee["produits"] == [{"id": "p2", "frequence": None}, {"id": "p3", "frequence": 7},
                                  {"id": "p4", "frequence": 4}]
    assert _effet(_appareil(r, "Dermatologie"), "Éruption cutanée")["produits"] == [{"id": "p3", "frequence": 3}]


def test_plusieurs_groupes_garde_la_frequence_la_plus_elevee(base):
    sortie, _ = base
    r = effets(sortie, ["p4"])
    # groupe 7 : peu fréquent (3) ; groupe 8 : fréquent (2) → fréquent
    assert _effet(_appareil(r, "Système cardiovasculaire"), "Hémorragie")["produits"] == [{"id": "p4", "frequence": 2}]
    # groupe 8 seul cite la diarrhée, sans fréquence
    assert _effet(_appareil(r, "Système digestif"), "Diarrhée")["produits"] == [{"id": "p4", "frequence": None}]


def test_frequence_precisee_prime_sur_non_precisee():
    from synapse_admin.vidal_effets import fusion
    rangs = {2: 2, 4: 4}
    assert fusion(None, 4, rangs) == 4 and fusion(4, None, rangs) == 4
    assert fusion(4, 2, rangs) == 2 and fusion(None, None, rangs) is None


def test_appareil_sans_nom_ou_absent_jamais_invente(base):
    sortie, _ = base
    r = effets(sortie, ["p3", "p4"])
    noms = {a["nom"] for a in r.appareils}
    assert NON_CLASSE in noms                                   # apparatusId vide
    assert "Appareil VIDAL n° 999" in noms                      # numéro sans nom validé : affiché tel quel
    assert all(a["id"] != 400 or a["nom"] == "Système cardiovasculaire" for a in r.appareils)


def test_frequences_et_source(base):
    sortie, _ = base
    r = effets(sortie, ["p2"])
    assert r.frequences[0] == {"id": 7, "nom": "Très fréquent", "rang": 1}
    assert [f["rang"] for f in r.frequences] == sorted(f["rang"] for f in r.frequences)
    assert r.source.startswith("© VIDAL")


def test_produit_sans_effet_signale(base):
    sortie, _ = base
    r = effets(sortie, ["p6", "p2"])                             # DIPROSONE : groupe 9 sans effet dans la mini-base
    p6 = next(p for p in r.produits if p["id"] == "p6")
    assert p6["sans_donnees"] is True
    assert next(p for p in r.produits if p["id"] == "p2")["sans_donnees"] is False


def test_base_vidal_sans_tables_d_effets(tmp_path):
    sortie = tmp_path / "a.sqlite"
    resume = publier(vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"),
                     liaison_yaml(tmp_path / "l.yaml"), None, sortie, appareils=APPAREILS)
    assert resume["effets"] == 0
    r = effets(sortie, ["p2"])
    assert r.appareils == [] and r.produits[0]["sans_donnees"] is True


def test_analyse_publiee_avant_les_effets(tmp_path, base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    c.executescript("DROP TABLE groupe_effet;")
    c.close()
    with pytest.raises(LookupError):
        effets(sortie, ["p2"])


# --- API ------------------------------------------------------------------------------------------------------------

@pytest.fixture
def client(tmp_path, base):
    from fastapi.testclient import TestClient

    from synapse_api.app import creer_app
    from synapse_api.config import Config
    sortie, _ = base
    return TestClient(creer_app(Config(nomenclature=tmp_path / "n.sqlite", analyse=sortie, cles=("k",))))


def test_api_effets(client):
    r = client.post("/v1/effets", json={"produits": ["p2", "p3", "zz"]}, headers={"X-Cle-API": "k"})
    assert r.status_code == 200
    d = r.json()
    assert d["inconnus"] == ["zz"] and [p["id"] for p in d["produits"]] == ["p2", "p3"]
    assert {a["nom"] for a in d["appareils"]} >= {"Système digestif", "Système cardiovasculaire"}
    assert d["source"].startswith("© VIDAL") and d["avertissement"]
    assert d["frequences"][0]["nom"] == "Très fréquent"


def test_api_effets_validation(client):
    h = {"X-Cle-API": "k"}
    assert client.post("/v1/effets", json={"produits": []}, headers=h).status_code == 422
    assert client.post("/v1/effets", json={"produits": ["p2"]}).status_code == 401


def test_api_effets_publication_ancienne(client, base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    c.executescript("DROP TABLE groupe_effet;")
    c.close()
    r = client.post("/v1/effets", json={"produits": ["p2"]}, headers={"X-Cle-API": "k"})
    assert r.status_code == 503 and "publier" in r.json()["detail"]


# --- Contrat app ↔ API ----------------------------------------------------------------------------------------------

FIXTURE_APP = Path(__file__).resolve().parents[2] / "app/test/fixtures/api_effets.json"
DEMANDE_APP = {"produits": ["p2", "p3", "p4", "p6", "zzz"]}


def test_fixture_app_effets_identique_a_l_api(client):
    """Réponse réelle de /v1/effets (mini-base factice). Régénérer : SYNAPSE_MAJ_FIXTURES=1 uv run pytest ce fichier."""
    r = client.post("/v1/effets", json=DEMANDE_APP, headers={"X-Cle-API": "k"})
    assert r.status_code == 200
    texte = json.dumps({"demande": DEMANDE_APP, "reponse": r.json()}, ensure_ascii=False, indent=2) + "\n"
    if os.environ.get("SYNAPSE_MAJ_FIXTURES"):
        FIXTURE_APP.write_text(texte, encoding="utf-8")
    assert FIXTURE_APP.read_text(encoding="utf-8") == texte


def test_fichier_des_appareils_valides():
    from synapse_admin.vidal_effets import appareils_valides
    noms = appareils_valides()
    assert noms[400] == "Système cardiovasculaire" and noms[404] == "Système digestif" and noms[2327]
    assert len(noms) == 27 and all(n.strip() == n and n for n in noms.values())
