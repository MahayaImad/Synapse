"""Fiches VIDAL par groupe DCI : lecture du gabarit HTML et publication (fiche fictive, aucun contenu VIDAL)."""
import json
import sqlite3
from pathlib import Path

import pytest

from synapse_admin.vidal_fiches import FicheInvalide, lire_fiche, publier_fiches

FIXTURE = Path(__file__).parent / "fixtures" / "fiche_fictive_6.html"


@pytest.fixture(scope="module")
def fiche():
    return lire_fiche(FIXTURE.read_text(encoding="utf-8"))


def rubrique(fiche, code):
    return next(r for r in fiche.rubriques if r.code == code)


def textes(r):
    return [(b.type, b.texte, b.niveau) for b in r.blocs]


def test_entete(fiche):
    assert fiche.groupe == 6
    assert fiche.titre == "FICTIVOL cinq cents milligrammes cp"
    assert (fiche.modifie_le, fiche.revise_le) == ("2021-03-02", "2022-05-04")
    assert fiche.atc == "Z01AA01 - FICTIVOL"
    assert fiche.vigilance == "Soyez prudent"


def test_rubriques_dans_l_ordre_sans_la_substance(fiche):
    assert [r.code for r in fiche.rubriques] == [
        "ind", "dos", "Modalitsdadministrationdutraitement", "con", "prec", "int", "prla",
        "Informationdesprofessionnelsdesantetdespatients", "ade"]
    assert rubrique(fiche, "dos").titre == "Posologie"


def test_indications(fiche):
    assert textes(rubrique(fiche, "ind")) == [
        ("texte", "Ce médicament est indiqué dans les cas suivants :", None),
        ("element", "Maladie imaginaire", None)]


def test_posologie_texte_exact(fiche):
    assert textes(rubrique(fiche, "dos")) == [
        ("titre", "Unité de prise", None), ("texte", "comprimé", None), ("element", "fictivol : 500 mg", None),
        ("titre", "Posologie", None), ("titre", "Adulte", None), ("element", "Poids >= 40 kg", None),
        ("element", "Maladie imaginaire", None), ("element", "1 comprimé 2 fois par jour", None)]


def test_contre_indications_avec_niveau(fiche):
    assert textes(rubrique(fiche, "con")) == [
        ("titre", "Niveau de gravité : Contre-indication absolue", "X"),
        ("element", "Enfant de moins de 6 ans", "X"),
        ("element", "Hypersensibilité au fictivol", "X")]


def test_precautions(fiche):
    assert textes(rubrique(fiche, "prec"))[-1] == (
        "element", "Insuffisance rénale sévère : clairance de la créatinine < 30 ml/min", "II")


def test_interactions(fiche):
    assert textes(rubrique(fiche, "int")) == [
        ("note", "Avertissement fictif sur les interactions.", None),
        ("titre", "Niveau de gravité : Association déconseillée", "III"),
        ("titre", "Fictivol + Imaginaires", "III"), ("titre", "Fictivol + Chimériques", "III"),
        ("element", "Risques et mécanismes : Risque fictif de somnolence.", "III"),
        ("element", "Conduite à tenir : N/A", "III")]


def test_grossesse_grille(fiche):
    r = rubrique(fiche, "prla")
    assert r.grossesse == {"mois": [{"de": 1, "a": 3, "niveau": "III"}, {"de": 4, "a": 9, "niveau": "II"}],
                           "allaitement": "X",
                           "legendes": {"III": "Déconseillé", "II": "Précaution", "X": "Contre-indiqué"}}


def test_effets_indesirables_par_systeme_et_colonne(fiche):
    assert textes(rubrique(fiche, "ade")) == [
        ("titre", "SYSTÈME DIGESTIF", None),
        ("element", "Fréquence de moyenne à élevée (≥1/1 000) : Nausée (Fréquent) ; Ballonnement (Peu fréquent)", None),
        ("element", "Fréquence inconnue : Hoquet", None),
        ("titre", "DERMATOLOGIE", None),
        ("element", "Fréquence basse (<1/1 000) : Rougeur (Rare)", None)]


def test_fiche_sans_identifiant_refusee():
    with pytest.raises(FicheInvalide):
        lire_fiche("<html><body><p>rien</p></body></html>")


def test_identifiant_pied_de_page_incoherent_refuse():
    html = FIXTURE.read_text(encoding="utf-8").replace("VMP id : 6", "VMP id : 7")
    with pytest.raises(FicheInvalide):
        lire_fiche(html)


def test_publier(tmp_path):
    dossier = tmp_path / "html"
    dossier.mkdir()
    (dossier / "vmp_6.html").write_text(FIXTURE.read_text(encoding="utf-8"), encoding="utf-8")
    (dossier / "vmp_8.html").write_text("<html><body>cassée</body></html>", encoding="utf-8")
    (dossier / "autre.txt").write_text("ignoré", encoding="utf-8")
    sortie = tmp_path / "fiches.sqlite"
    r = publier_fiches(dossier, sortie, {"date": "Novembre 2026", "livraison": "999"})
    assert r == {"fiches": 1, "invalides": ["vmp_8.html"], "passages": 21}
    c = sqlite3.connect(sortie)
    meta = dict(c.execute("SELECT cle, valeur FROM meta"))
    assert meta["vidal_date"] == "Novembre 2026" and meta["vidal_livraison"] == "999" and meta["fiches"] == "1"
    gid, titre, revise, contenu = c.execute("SELECT groupe, titre, revise_le, contenu FROM fiche").fetchone()
    assert (gid, titre, revise) == (6, "FICTIVOL cinq cents milligrammes cp", "2022-05-04")
    assert json.loads(contenu)["rubriques"][0]["code"] == "ind"
    # recherche plein texte sans accents
    hits = c.execute("SELECT groupe, rubrique, texte FROM passage_fts WHERE passage_fts MATCH 'creatinine'").fetchall()
    assert hits == [(6, "prec", "Insuffisance rénale sévère : clairance de la créatinine < 30 ml/min")]
    # le contexte (titres au-dessus du passage) est indexé, et la grille grossesse donne des passages lisibles
    ctx = c.execute("SELECT contexte, texte, niveau FROM passage_fts WHERE passage_fts MATCH 'adulte' "
                    "AND texte = '1 comprimé 2 fois par jour'").fetchall()
    assert ctx == [("Posologie > Posologie > Adulte", "1 comprimé 2 fois par jour", None)]
    assert c.execute("SELECT texte, niveau FROM passage WHERE rubrique='prla' ORDER BY rowid").fetchall() == [
        ("Grossesse (mois 1 à 3) : Déconseillé", "III"), ("Grossesse (mois 4 à 9) : Précaution", "II"),
        ("Allaitement : Contre-indiqué", "X")]


def _dossier(tmp_path, groupes=(6,)):
    d = tmp_path / "html"
    d.mkdir()
    gabarit = FIXTURE.read_text(encoding="utf-8")
    for g in groupes:
        html = gabarit.replace('class="mono" id="6"', f'class="mono" id="{g}"').replace("VMP id : 6", f"VMP id : {g}")
        (d / f"vmp_{g}.html").write_text(html, encoding="utf-8")
    return d


def test_cli_fiches(tmp_path):
    from test_vidal_analyse import vidal_db
    from typer.testing import CliRunner

    from synapse_admin.cli import app
    v = vidal_db(tmp_path / "v.db")
    r = CliRunner().invoke(app, ["--workdir", str(tmp_path / "w"), "vidal", "fiches", "--vidal", str(v),
                                 "--dossier", str(_dossier(tmp_path, (6, 11)))])
    assert r.exit_code == 0, r.output
    sortie = tmp_path / "w" / "vidal" / "fiches-vidal-999.sqlite"
    assert sortie.exists() and "2 fiches" in r.output and str(sortie) in r.output


def test_cli_fiches_signale_les_invalides(tmp_path):
    from test_vidal_analyse import vidal_db
    from typer.testing import CliRunner

    from synapse_admin.cli import app
    d = _dossier(tmp_path)
    (d / "vmp_9.html").write_text("<html></html>", encoding="utf-8")
    r = CliRunner().invoke(app, ["vidal", "fiches", "--vidal", str(vidal_db(tmp_path / "v.db")), "--dossier", str(d),
                                 "--sortie", str(tmp_path / "f.sqlite")])
    assert r.exit_code == 0 and "1 illisible" in r.output and "vmp_9.html" in r.output
