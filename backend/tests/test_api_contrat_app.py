"""Contrat app ↔ API : la fixture JSON utilisée par les tests de l'app est la réponse réelle de /v1/analyse
(mini-base VIDAL factice, aucune donnée VIDAL). Régénérer : SYNAPSE_MAJ_FIXTURES=1 uv run pytest ce fichier."""
import json
import os
from pathlib import Path

from test_api import CLE, client  # noqa: F401  (fixture pytest)

FIXTURE = Path(__file__).resolve().parents[2] / "app/test/fixtures/api_analyse.json"
DEMANDE = {"produits": ["p2", "p3", "p8", "zzz"]}


def test_fixture_app_identique_a_l_api(client):  # noqa: F811
    r = client.post("/v1/analyse", json=DEMANDE, headers=CLE)
    assert r.status_code == 200
    attendu = {"demande": DEMANDE, "reponse": r.json()}
    texte = json.dumps(attendu, ensure_ascii=False, indent=2) + "\n"
    if os.environ.get("SYNAPSE_MAJ_FIXTURES"):
        FIXTURE.write_text(texte, encoding="utf-8")
    assert FIXTURE.read_text(encoding="utf-8") == texte
