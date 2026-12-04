"""Recherche hybride dans les fiches VIDAL : plein texte + vecteurs (encodeur factice, aucun contenu VIDAL)."""
import json
import re
import sqlite3
import threading
import unicodedata
import zlib
from http.server import BaseHTTPRequestHandler, HTTPServer

import numpy as np
import pytest
from test_vidal_fiches import _dossier

from synapse_admin.vidal_fiches import publier_fiches
from synapse_admin.vidal_recherche import (
    EncodeurIndisponible,
    EncodeurOllama,
    ModeleDifferent,
    calculer_vecteurs,
    rechercher,
)

# Concepts partagés : le faux encodeur rapproche des mots différents, comme le ferait un vrai modèle
CONCEPTS = {"sommeil": "somnolence", "somnolence": "somnolence", "endormi": "somnolence",
            "rein": "renal", "renale": "renal", "renal": "renal", "النوم": "somnolence"}


class FauxEncodeur:
    modele = "faux-m3"

    def __init__(self):
        self.appels = 0

    def encoder(self, textes):
        self.appels += 1
        out = np.zeros((len(textes), 1024), dtype=np.float32)
        for i, t in enumerate(textes):
            t = "".join(c for c in unicodedata.normalize("NFD", t.lower()) if unicodedata.category(c) != "Mn")
            for mot in re.findall(r"\w+", t):
                if len(mot) >= 5 or mot in CONCEPTS:          # les mots-outils ne portent pas de sens
                    out[i, zlib.crc32(CONCEPTS.get(mot, mot).encode()) % 1024] += 1
        n = np.linalg.norm(out, axis=1, keepdims=True)
        return out / np.where(n == 0, 1, n)


@pytest.fixture
def fiches(tmp_path):
    f = tmp_path / "fiches.sqlite"
    publier_fiches(_dossier(tmp_path, (6, 11)), f, {"date": "Novembre 2026", "livraison": "999"})
    return f


def test_vecteurs_un_par_texte_distinct_et_reprise(fiches):
    enc = FauxEncodeur()
    r = calculer_vecteurs(fiches, enc, lot=4)
    c = sqlite3.connect(fiches)
    distincts = c.execute("SELECT count(*) FROM (SELECT DISTINCT contexte, texte FROM passage)").fetchone()[0]
    assert r == {"nouveaux": distincts, "total": distincts}
    assert distincts * 2 == c.execute("SELECT count(*) FROM passage").fetchone()[0]   # deux fiches identiques
    v = np.frombuffer(c.execute("SELECT v FROM vecteur LIMIT 1").fetchone()[0], dtype=np.float16)
    assert v.shape == (1024,) and abs(float(np.linalg.norm(v.astype(np.float32))) - 1) < 1e-2
    assert dict(c.execute("SELECT cle, valeur FROM meta"))["vecteurs_modele"] == "faux-m3"
    assert calculer_vecteurs(fiches, enc) == {"nouveaux": 0, "total": distincts}       # reprise : rien à refaire


def test_vecteurs_autre_modele_refuse(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())
    autre = FauxEncodeur()
    autre.modele = "autre"
    with pytest.raises(ModeleDifferent):
        calculer_vecteurs(fiches, autre)
    assert calculer_vecteurs(fiches, autre, refaire=True)["nouveaux"] > 0


def test_mots_cles_sans_accents_et_limite_aux_groupes(fiches):
    r = rechercher(fiches, [6], "clairance de la creatinine ?", None)
    assert r.mode == "mots-clés"
    p0 = r.passages[0]
    assert (p0.groupe, p0.rubrique, p0.texte) == (
        6, "prec", "Insuffisance rénale sévère : clairance de la créatinine < 30 ml/min")
    assert {p.groupe for p in r.passages} == {6}
    assert rechercher(fiches, [999], "creatinine", None).passages == []


def test_mots_cles_ne_trouve_pas_le_langage_courant(fiches):
    assert rechercher(fiches, [6], "est-ce que ça donne sommeil ?", None).passages == []


def test_hybride_trouve_par_le_sens(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())
    r = rechercher(fiches, [6], "est-ce que ça donne sommeil ?", FauxEncodeur(), seuil=0.1)
    assert r.mode == "hybride"
    assert r.passages[0].texte == "Risques et mécanismes : Risque fictif de somnolence."
    assert r.passages[0].niveau == "III" and r.passages[0].contexte.startswith("Interactions médicamenteuses")


def test_hybride_question_en_arabe(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())
    r = rechercher(fiches, [6], "هل يسبب النوم", FauxEncodeur(), seuil=0.1)
    assert r.passages and r.passages[0].texte.endswith("somnolence.")


def test_hybride_combine_les_deux_classements(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())
    r = rechercher(fiches, [6], "créatinine rein", FauxEncodeur(), seuil=0.2, limite=3)
    assert r.passages[0].texte.startswith("Insuffisance rénale sévère")
    assert len(r.passages) <= 3


def test_seuil_rien_de_proche_donne_incertain(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())
    assert rechercher(fiches, [6], "xyzzy plugh", FauxEncodeur(), seuil=0.5).passages == []


def test_encodeur_en_panne_repli_mots_cles(fiches):
    calculer_vecteurs(fiches, FauxEncodeur())

    class EnPanne(FauxEncodeur):
        def encoder(self, textes):
            raise EncodeurIndisponible("injoignable")
    r = rechercher(fiches, [6], "creatinine", EnPanne())
    assert r.mode == "mots-clés" and r.passages


def test_sans_vecteurs_ou_autre_modele_repli_mots_cles(fiches):
    assert rechercher(fiches, [6], "creatinine", FauxEncodeur()).mode == "mots-clés"
    calculer_vecteurs(fiches, FauxEncodeur())
    autre = FauxEncodeur()
    autre.modele = "autre"
    assert rechercher(fiches, [6], "creatinine", autre).mode == "mots-clés"


@pytest.fixture
def faux_ollama():
    recu = []

    class H(BaseHTTPRequestHandler):
        def do_POST(self):
            corps = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            recu.append((self.path, corps))
            rep = json.dumps({"model": corps["model"], "embeddings": [[3.0, 4.0] for _ in corps["input"]]}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(rep)))
            self.end_headers()
            self.wfile.write(rep)

        def log_message(self, *a):
            pass
    srv = HTTPServer(("127.0.0.1", 0), H)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    yield f"http://127.0.0.1:{srv.server_port}", recu
    srv.shutdown()


def test_encodeur_ollama(faux_ollama):
    url, recu = faux_ollama
    v = EncodeurOllama(url, "bge-m3").encoder(["a", "b"])
    assert recu == [("/api/embed", {"model": "bge-m3", "input": ["a", "b"]})]
    assert v.shape == (2, 2) and np.allclose(v[0], [0.6, 0.8])


def test_encodeur_ollama_injoignable():
    with pytest.raises(EncodeurIndisponible):
        EncodeurOllama("http://127.0.0.1:9", "bge-m3", delai=1).encoder(["a"])


def test_cli_vecteurs(fiches, faux_ollama, monkeypatch):
    from typer.testing import CliRunner

    from synapse_admin.cli import app
    url, _ = faux_ollama
    r = CliRunner().invoke(app, ["vidal", "vecteurs", "--fiches", str(fiches), "--url", url, "--lot", "8"])
    assert r.exit_code == 0, r.output
    assert "vecteurs calculés" in r.output and "bge-m3" in r.output
    r = CliRunner().invoke(app, ["vidal", "vecteurs", "--fiches", str(fiches), "--url", url, "--modele", "autre"])
    assert r.exit_code == 1 and "--refaire" in r.output


def test_cli_vecteurs_ollama_absent(fiches):
    from typer.testing import CliRunner

    from synapse_admin.cli import app
    r = CliRunner().invoke(app, ["vidal", "vecteurs", "--fiches", str(fiches), "--url", "http://127.0.0.1:9"])
    assert r.exit_code == 1 and "ollama pull bge-m3" in r.output


def test_mots_cles_sans_index_global(fiches):
    # La recherche ne parcourt que les passages des fiches de l'ordonnance, jamais l'index de toutes les fiches
    c = sqlite3.connect(fiches)
    c.execute("DROP TABLE passage_fts")
    c.commit()
    c.close()
    r = rechercher(fiches, [6], "clairance de la creatinine ?", None)
    assert r.passages[0].texte.startswith("Insuffisance rénale sévère")


def test_mots_cles_prefixe_et_classement(fiches):
    textes = [p.texte for p in rechercher(fiches, [6], "somnol créat", None).passages]
    assert set(textes) == {"Risques et mécanismes : Risque fictif de somnolence.",
                           "Insuffisance rénale sévère : clairance de la créatinine < 30 ml/min"}


@pytest.mark.parametrize("question", ["comment prendre les deux médicaments ?", "combien de fois par jour ?",
                                      "quelle dose ?", "كيف آخذ الدواء"])
def test_question_de_prise_trouve_la_posologie(fiches, question):
    # « comment prendre » ne contient aucun mot de la fiche : le thème de la question ajoute « posologie »
    r = rechercher(fiches, [6, 11], question, None)
    assert r.passages and r.passages[0].contexte.startswith(("Posologie", "Modalités d'administration"))
    assert {p.groupe for p in r.passages if p.contexte.startswith("Posologie")} == {6, 11}


def test_theme_grossesse_et_mots_generiques_ignores(fiches):
    r = rechercher(fiches, [6], "est-ce que je peux le donner à une femme enceinte ?", None)
    assert r.passages and "rossesse" in r.passages[0].contexte + r.passages[0].texte
    assert rechercher(fiches, [6], "les deux médicaments", None).passages == []
