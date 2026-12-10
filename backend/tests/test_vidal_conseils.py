"""Conseils associés à l'ordonnance : passages par thème, rédaction vérifiée, publication (fiche FICTIVE, faux Claude,
aucun contenu VIDAL, aucun appel réel)."""
import json
import os
import sqlite3
from pathlib import Path
from types import SimpleNamespace

import anthropic
import httpx2
import pytest
from test_vidal_analyse import liaison_yaml, nomenclature_db, vidal_db
from test_vidal_fiches import _dossier

from synapse_admin.vidal_analyse import publier
from synapse_admin.vidal_claude import phrase_refusee
from synapse_admin.vidal_conseils import Redacteur, passages_conseil, publier_conseils
from synapse_admin.vidal_fiches import publier_fiches
from synapse_admin.vidal_recherche import Trouve


class FauxClaude:
    """Faux client : une réponse par appel (la dernière se répète), ou une erreur."""

    def __init__(self, *reponses, erreur=None):
        self.appels, self._reponses, self._erreur = [], list(reponses), erreur
        self.beta = SimpleNamespace(messages=SimpleNamespace(create=self._create))

    def _create(self, **kw):
        self.appels.append(kw)
        if self._erreur:
            raise self._erreur
        r = self._reponses.pop(0) if len(self._reponses) > 1 else self._reponses[0]
        texte = r if isinstance(r, str) else json.dumps(r, ensure_ascii=False)
        return SimpleNamespace(stop_reason="end_turn", content=[SimpleNamespace(type="text", text=texte)])


def conseil(theme, fr, ar, sources):
    return {"theme": theme, "texte_fr": fr, "texte_ar": ar, "sources": sources}


@pytest.fixture
def fiches(tmp_path):
    f = tmp_path / "fiches.sqlite"
    publier_fiches(_dossier(tmp_path, (6, 11)), f, {"date": "Novembre 2026", "livraison": "999"})
    c = sqlite3.connect(f)
    c.executemany("INSERT INTO passage (groupe, rubrique, contexte, texte, niveau) VALUES (?,?,?,?,?)", [
        (6, "prec", "Précautions > Niveau de gravité : Précautions",
         "Somnolence : prudence en cas de conduite de véhicules ou d'utilisation de machines", "II"),
        (6, "rlt", "Risques liés au traitement", "Photosensibilisation : éviter l'exposition au soleil et aux UV", None),
        (6, "msr", "Mesures à associer au traitement", "Boire au moins 1,5 litre d'eau par jour", None),
    ])
    c.commit()
    c.close()
    return f


def test_passages_par_theme(fiches):
    themes = {(p.theme, p.texte) for p in passages_conseil(fiches, 6)}
    assert ("prise", "Administrer au cours du repas") in themes
    assert ("information", "Info du patient : boire beaucoup d'eau") in themes
    assert ("grossesse", "Allaitement : Contre-indiqué") in themes
    assert ("conduite", "Somnolence : prudence en cas de conduite de véhicules ou d'utilisation de machines") in themes
    assert ("soleil", "Photosensibilisation : éviter l'exposition au soleil et aux UV") in themes
    assert ("mesures", "Boire au moins 1,5 litre d'eau par jour") in themes
    # ni posologie, ni contre-indications, ni effets indésirables, ni précaution sans mot de conduite ou de soleil
    assert not any(t.startswith(("1 comprimé", "Enfant de moins", "Fréquence", "Insuffisance rénale")) for _, t in themes)


def test_imperatif_tolere():
    p = [Trouve(1, 6, "rlt", "Risques liés au traitement", "Photosensibilisation : éviter l'exposition au soleil", None, 0)]
    assert phrase_refusee("Évitez l'exposition au soleil pendant le traitement.", p, {}) is None
    assert phrase_refusee("Évitez l'alcool, sans risque sinon.", p, {}) is not None    # formule rassurante absente
    assert phrase_refusee("Surveillez votre tension.", p, {}) is not None              # terme absent des passages


def redacteur(*reponses, erreur=None):
    client = FauxClaude(*reponses, erreur=erreur)
    return Redacteur(client, "claude-test"), client


def test_conseils_valides_avec_leurs_passages(fiches):
    passages = passages_conseil(fiches, 6)
    i_repas = next(i for i, p in enumerate(passages) if p.texte == "Administrer au cours du repas")
    r, client = redacteur({"conseils": [conseil("prise", "Prenez ce médicament au cours du repas.",
                                                "تناول هذا الدواء أثناء الوجبة.", [i_repas])]})
    conseils = r.rediger(passages, "FICTIVOL")
    assert [(c.theme, c.texte_fr) for c in conseils] == [("prise", "Prenez ce médicament au cours du repas.")]
    assert [p.texte for p in conseils[0].sources] == ["Administrer au cours du repas"]
    envoye = json.dumps(client.appels[0]["messages"], ensure_ascii=False)
    assert "Administrer au cours du repas" in envoye and "FICTIVOL" in envoye
    assert client.appels[0]["output_config"]["format"]["type"] == "json_schema"


def test_conseil_hors_regle_reecrit_puis_retire(fiches):
    passages = passages_conseil(fiches, 6)
    i_eau = next(i for i, p in enumerate(passages) if p.texte.startswith("Boire au moins"))
    faux = conseil("mesures", "Buvez 3 litres d'eau par jour.", "اشرب 3 لترات من الماء يوميا.", [i_eau])
    juste = conseil("mesures", "Buvez au moins 1,5 litre d'eau par jour.", "اشرب 1,5 لتر من الماء على الأقل يوميا.", [i_eau])
    r, client = redacteur({"conseils": [faux]}, {"conseils": [juste]})
    assert [c.texte_fr for c in r.rediger(passages, "FICTIVOL")] == [juste["texte_fr"]]
    assert "nombre absent des passages" in client.appels[1]["messages"][-1]["content"]
    r, _ = redacteur({"conseils": [faux]})
    assert r.rediger(passages, "FICTIVOL") == []
    assert r.refus == 1


def test_arabe_avec_un_autre_nombre_refuse(fiches):
    passages = passages_conseil(fiches, 6)
    i_eau = next(i for i, p in enumerate(passages) if p.texte.startswith("Boire au moins"))
    r, _ = redacteur({"conseils": [conseil("mesures", "Buvez au moins 1,5 litre d'eau par jour.",
                                           "اشرب ٢ لتر من الماء يوميا.", [i_eau])]})
    assert r.rediger(passages, "FICTIVOL") == []


def test_sans_source_ou_theme_inconnu_refuse(fiches):
    passages = passages_conseil(fiches, 6)
    r, _ = redacteur({"conseils": [conseil("prise", "Prenez-le au repas.", "خذه مع الطعام.", []),
                                   conseil("divers", "Prenez-le au repas.", "خذه مع الطعام.", [0])]})
    assert r.rediger(passages, "FICTIVOL") == []


def test_panne_aucun_conseil_et_erreur_signalee(fiches):
    r, _ = redacteur(erreur=anthropic.APIConnectionError(request=httpx2.Request("POST", "https://api.anthropic.com")))
    assert r.rediger(passages_conseil(fiches, 6), "FICTIVOL") == [] and r.pannes == 1


def test_aucun_passage_aucun_appel():
    r, client = redacteur({"conseils": []})
    assert r.rediger([], "X") == [] and client.appels == []


# --- Publication -----------------------------------------------------------------------------------------------

@pytest.fixture
def analyse(tmp_path):
    a = tmp_path / "analyse.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"), liaison_yaml(tmp_path / "l.yaml"),
            None, a)
    return a


def toujours_valide(passages, nom):
    i = next(i for i, p in enumerate(passages) if p.theme == "prise")
    return {"conseils": [conseil("prise", "Prenez ce médicament au cours du repas.", "تناول هذا الدواء أثناء الوجبة.", [i])]}


class ClaudeParGroupe(FauxClaude):
    """Répond selon les passages reçus (un conseil sur la prise)."""

    def _create(self, **kw):
        self.appels.append(kw)
        texte = kw["messages"][0]["content"]
        num = next(l.split("]")[0].strip("[") for l in texte.splitlines() if "Administrer au cours du repas" in l)
        reponse = {"conseils": [conseil("prise", "Prenez ce médicament au cours du repas.",
                                        "تناول هذا الدواء أثناء الوجبة.", [int(num)])]}
        return SimpleNamespace(stop_reason="end_turn",
                               content=[SimpleNamespace(type="text", text=json.dumps(reponse, ensure_ascii=False))])


def test_publication_reprise_et_limite(tmp_path, fiches, analyse):
    sortie = tmp_path / "conseils.sqlite"
    client = ClaudeParGroupe()
    r = publier_conseils(fiches, analyse, sortie, Redacteur(client, "claude-test"), limite=1)
    assert r["groupes"] == 1 and r["conseils"] == 1
    r = publier_conseils(fiches, analyse, sortie, Redacteur(client, "claude-test"))
    assert r["groupes"] == 1 and r["deja_faits"] == 1          # groupe 6 et 11 : le premier n'est pas refait
    c = sqlite3.connect(sortie)
    assert c.execute("SELECT count(*) FROM groupe").fetchone()[0] == 2
    ligne = c.execute("SELECT theme, texte_fr, texte_ar, statut FROM conseil").fetchone()
    assert ligne[0] == "prise" and ligne[3] == "a_valider"
    src = c.execute("SELECT rubrique, contexte, texte FROM conseil_source").fetchone()
    assert src[2] == "Administrer au cours du repas"
    meta = dict(c.execute("SELECT cle, valeur FROM meta"))
    assert meta["vidal_livraison"] == "999" and meta["modele"] == "claude-test"
    assert len(client.appels) == 2


# --- Commande ---------------------------------------------------------------------------------------------------

def test_cli_conseils(tmp_path, fiches, analyse, monkeypatch):
    from typer.testing import CliRunner

    import synapse_admin.vidal_conseils as vc
    from synapse_admin.cli import app
    monkeypatch.setenv("ANTHROPIC_API_KEY", "sk-ant-test")
    monkeypatch.setattr(vc, "client_claude", lambda: ClaudeParGroupe())
    sortie = tmp_path / "c.sqlite"
    r = CliRunner().invoke(app, ["vidal", "conseils", "--fiches", str(fiches), "--analyse", str(analyse),
                                 "--sortie", str(sortie), "--limite", "1"])
    assert r.exit_code == 0, r.output
    assert "1 groupe(s) traité(s)" in r.output and "1 conseil(s)" in r.output and str(sortie) in r.output
    assert "0 en panne" in r.output


def test_cli_conseils_sans_cle(tmp_path, fiches, analyse, monkeypatch):
    from typer.testing import CliRunner

    from synapse_admin.cli import app
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)
    r = CliRunner().invoke(app, ["vidal", "conseils", "--fiches", str(fiches), "--analyse", str(analyse),
                                 "--sortie", str(tmp_path / "c.sqlite")])
    assert r.exit_code != 0 and "ANTHROPIC_API_KEY" in r.output


# --- API --------------------------------------------------------------------------------------------------------

@pytest.fixture
def api(tmp_path, fiches, analyse):
    from fastapi.testclient import TestClient

    from synapse_api.app import creer_app
    from synapse_api.config import Config
    sortie = tmp_path / "conseils.sqlite"
    publier_conseils(fiches, analyse, sortie, Redacteur(ClaudeParGroupe(), "claude-test"))

    def client(non_valides=True):
        cfg = Config(nomenclature=tmp_path / "n.sqlite", analyse=analyse, cles=("k",), fiches=fiches,
                     conseils=sortie, conseils_non_valides=non_valides)
        return TestClient(creer_app(cfg))
    return client, sortie


H = {"X-Cle-API": "k"}


def test_api_conseils(api):
    client, _ = api
    d = client().post("/v1/conseils", json={"produits": ["p3", "p11", "p2", "zzz"]}, headers=H).json()
    par_id = {p["id"]: p for p in d["produits"]}
    c = par_id["p3"]["conseils"][0]
    assert (c["theme"], c["statut"]) == ("prise", "a_valider") and c["texte_ar"]
    s = c["sources"][0]
    assert s["texte"] == "Administrer au cours du repas" and s["groupe"] == 6 and s["citation"].startswith("© VIDAL")
    assert par_id["p2"]["conseils"] == [] and par_id["p2"]["sans_conseil"]      # groupe 5 : pas de fiche
    assert d["inconnus"] == ["zzz"] and d["a_valider"] is True
    assert d["source"].startswith("© VIDAL") and d["avertissement"]


def test_api_conseils_valides_seulement(api):
    client, _ = api
    d = client(non_valides=False).post("/v1/conseils", json={"produits": ["p3"]}, headers=H).json()
    assert d["produits"][0]["conseils"] == [] and d["a_valider"] is False


def test_api_conseils_non_installes_et_validation(tmp_path, analyse):
    from fastapi.testclient import TestClient

    from synapse_api.app import creer_app
    from synapse_api.config import Config
    c = TestClient(creer_app(Config(nomenclature=tmp_path / "n.sqlite", analyse=analyse, cles=("k",))))
    assert c.post("/v1/conseils", json={"produits": ["p3"]}, headers=H).status_code == 503
    assert c.post("/v1/conseils", json={"produits": []}, headers=H).status_code == 422
    assert c.post("/v1/conseils", json={"produits": ["p3"]}).status_code == 401


def test_config_conseils(monkeypatch, tmp_path):
    from synapse_api.config import lire_config
    for k, v in {"SYNAPSE_NOMENCLATURE": "n", "SYNAPSE_ANALYSE": "a", "SYNAPSE_API_CLES": "k",
                 "SYNAPSE_CONSEILS": str(tmp_path / "c.sqlite")}.items():
        monkeypatch.setenv(k, v)
    monkeypatch.delenv("SYNAPSE_CONSEILS_NON_VALIDES", raising=False)
    cfg = lire_config()
    assert cfg.conseils == tmp_path / "c.sqlite" and cfg.conseils_non_valides is True   # démonstration
    monkeypatch.setenv("SYNAPSE_CONSEILS_NON_VALIDES", "0")
    assert lire_config().conseils_non_valides is False


FIXTURE_APP = Path(__file__).resolve().parents[2] / "app/test/fixtures/api_conseils.json"


def test_fixture_app_conseils_identique_a_l_api(api):
    """Réponse réelle de /v1/conseils (fiche FICTIVE). Régénérer : SYNAPSE_MAJ_FIXTURES=1 uv run pytest ce fichier."""
    client, _ = api
    demande = {"produits": ["p3", "p11", "p2", "zzz"]}
    r = client().post("/v1/conseils", json=demande, headers=H)
    texte = json.dumps({"demande": demande, "reponse": r.json()}, ensure_ascii=False, indent=2) + "\n"
    if os.environ.get("SYNAPSE_MAJ_FIXTURES"):
        FIXTURE_APP.write_text(texte, encoding="utf-8")
    assert FIXTURE_APP.read_text(encoding="utf-8") == texte


def test_client_toujours_vers_anthropic(monkeypatch):
    """Les réglages qui branchent Claude Code ailleurs (Ollama…) ne détournent jamais la génération."""
    import synapse_admin.vidal_conseils as vc
    monkeypatch.setenv("ANTHROPIC_API_KEY", "sk-ant-test")
    monkeypatch.setenv("ANTHROPIC_BASE_URL", "http://localhost:11434")
    monkeypatch.setenv("ANTHROPIC_AUTH_TOKEN", "ollama")
    c = vc.client_claude()
    assert str(c.base_url).startswith("https://api.anthropic.com") and c.api_key == "sk-ant-test"
    assert c.auth_token is None


def test_pannes_successives_arretent_le_lot(tmp_path, fiches, analyse):
    panne = anthropic.NotFoundError("modèle introuvable", response=httpx2.Response(404, request=httpx2.Request(
        "POST", "https://api.anthropic.com/v1/messages")), body=None)
    r = publier_conseils(fiches, analyse, tmp_path / "c.sqlite", Redacteur(FauxClaude(erreur=panne), "claude-test"))
    assert r["arret"] and "NotFoundError" in r["arret"]
    assert r["conseils"] == 0 and r["traites"] == 0 and r["en_panne"] == 2
    assert sqlite3.connect(tmp_path / "c.sqlite").execute("SELECT count(*) FROM groupe").fetchone()[0] == 0
