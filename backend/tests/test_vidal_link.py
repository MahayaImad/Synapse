"""Liaison DCI algériennes → molécules VIDAL, sur une mini-base FACTICE au schéma VIDAL (aucune donnée VIDAL)."""
import sqlite3

import yaml
from typer.testing import CliRunner

from synapse_admin.cli import app
from synapse_admin.vidal_link import VidalIndex, components, lier_dci, write_liaison, load_choices

MOLECULES = [  # moleculeId, name, nameWithoutAccent, basemoleculeId
    (310, "amoxicilline", "amoxicilline", 310),
    (311, "amoxicilline sodique", "amoxicilline sodique", 310),
    (400, "acide clavulanique", "acide clavulanique", 400),
    (20, "acide acétylsalicylique", "acide acetylsalicylique", 20),
    (500, "salbutamol", "salbutamol", 500),
    (501, "salbutamol sulfate", "salbutamol sulfate", 500),
    (600, "darbépoétine alfa", "darbepoetine alfa", 600),
    (700, "flécaïnide acétate", "flecainide acetate", 701),
    (701, "flécaïnide", "flecainide", 701),
    (800, "rosuvastatine calcique", "rosuvastatine calcique", 801),
    (801, "rosuvastatine", "rosuvastatine", 801),
    (900, "ézétimibe", "ezetimibe", 900),
    (1000, "paracétamol", "paracetamol", 1000),
]
SYNONYMES = [(1, "acétaminophène", "acetaminophene", 1000)]


def vidal_db(path):
    c = sqlite3.connect(path)
    c.executescript("""
        CREATE TABLE molecule (moleculeId INT, name VARCHAR, nameWithoutAccent VARCHAR, mediaVidalIndex BOOLEAN,
                               role INT, useInComposition BOOLEAN, basemoleculeId INT);
        CREATE TABLE moleculesynonym (moleculeSynonymId INT, name VARCHAR, nameWithoutAccent VARCHAR);
        CREATE TABLE molecule_moleculesynonym (moleculeSynonymId INT, moleculeId INT);
        CREATE TABLE database_info (DateOfData VARCHAR, demo BOOLEAN, version INT, schema REAL, hebdoNumber INT,
                                    hebdoDate VARCHAR, livraisonNumber INT);
        INSERT INTO database_info VALUES ('Novembre 2026', 0, 315, 6.0, 3, '2026-11-16', 999);
    """)
    c.executemany("INSERT INTO molecule VALUES (?,?,?,1,1,1,?)", MOLECULES)
    for sid, name, nwa, mid in SYNONYMES:
        c.execute("INSERT INTO moleculesynonym VALUES (?,?,?)", (sid, name, nwa))
        c.execute("INSERT INTO molecule_moleculesynonym VALUES (?,?)", (sid, mid))
    c.commit()
    c.close()
    return path


def nomenclature_db(path, dcis):
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE produit (id TEXT, code_dci TEXT, dci TEXT)")
    c.executemany("INSERT INTO produit VALUES (?,?,?)", [(str(i), code, dci) for i, (code, dci) in enumerate(dcis)])
    c.execute("CREATE TABLE meta (cle TEXT, valeur TEXT)")
    c.execute("INSERT INTO meta VALUES ('version', '2026-08')")
    c.commit()
    c.close()
    return path


def test_components_decoupe_associations_sels_et_parentheses():
    assert components("AMOXICILLINE/ACIDE CLAVULANIQUE") == ["AMOXICILLINE", "ACIDE CLAVULANIQUE"]
    assert components("SALBUTAMOL SULFATE EXPRIME EN SALBUTAMOL") == ["SALBUTAMOL"]
    assert components("ACETYLSALICYLATE DE DL LYSINE EXPRIME EN ACIDE ACETYLSALICYLIQUE") == ["ACIDE ACETYLSALICYLIQUE"]
    assert components("FACTEUR X (F.C.E. HUM. REC.)") == ["FACTEUR X"]
    assert components("A + B") == ["A", "B"]
    assert components("ABACAVIR SULFATE EXPERIME EN ABACAVIR") == ["ABACAVIR"]
    assert components("ACEBUTOLOL SOUS FORME DE CHLORHYDRATE D'ACEBUTOLOL") == ["ACEBUTOLOL"]
    assert components("AMOXICILLINE/ACIDE CLAVULANIQUE RAPPORT 8/1") == ["AMOXICILLINE", "ACIDE CLAVULANIQUE"]
    assert components("ACIDE FUSIDIQUE OU FUSIDATE DE SODIUM SEL") == ["ACIDE FUSIDIQUE"]
    assert components("APRPITANT 80MG/APREPITANT 125MG") == ["APRPITANT", "APREPITANT"]
    assert components("QTE CORRESPONDANT EN AZELASTINE BASE") == ["AZELASTINE"]
    assert components("RUPATADINE S/F FUMARATE") == ["RUPATADINE"]
    assert components("SOUS FORME DE ACETYLSALICYLATE DE DL-LYSINE") == ["ACETYLSALICYLATE DE DL-LYSINE"]


def test_liaison_sure_par_nom_synonyme_et_ordre_des_mots(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    r = lier_dci("AMOXICILLINE/ACIDE CLAVULANIQUE", idx)
    assert [(c.statut, c.molecule_id) for c in r] == [("sur", 310), ("sur", 400)]
    assert lier_dci("ACETAMINOPHENE", idx)[0].molecule_id == 1000          # synonyme
    assert lier_dci("ACETATE DE FLECAINIDE", idx)[0].molecule_id == 700     # ordre des mots, « de » ignoré
    assert lier_dci("FLECAINIDE ACETATE", idx)[0].base_id == 701            # molécule de base pour les interactions


def test_variantes_et_sels_sont_a_verifier(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    darbe = lier_dci("DARBEPOETIN ALFA", idx)[0]
    assert (darbe.statut, darbe.methode, darbe.molecule_id) == ("a_verifier", "variante", 600)
    rosu, ezet = lier_dci("ROSUVASTATIN CALCIUM/EZETIMIB", idx)
    assert (rosu.statut, rosu.molecule_id) == ("a_verifier", 800)
    assert (ezet.statut, ezet.molecule_id) == ("a_verifier", 900)
    sel = lier_dci("SALBUTAMOL CHLORHYDRATE", idx)[0]                    # sel absent de VIDAL → molécule de base
    assert (sel.statut, sel.methode, sel.molecule_id) == ("a_verifier", "sans_sel", 500)


def test_introuvable_propose_des_candidats(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    r = lier_dci("AMOXICILINE", idx)[0]                                   # faute de frappe
    assert r.statut == "a_verifier" and r.methode == "approche" and r.molecule_id == 310
    inconnu = lier_dci("MOLECULE INVENTEE", idx)[0]
    assert inconnu.statut == "introuvable" and inconnu.molecule_id is None and len(inconnu.candidats) <= 3


def test_fichier_de_liaison_garde_les_decisions(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    dcis = {"DARBEPOETIN ALFA": ["12 L 176"], "AMOXICILLINE": ["13 A 001"], "MOLECULE INVENTEE": ["99 Z 001"]}
    out = tmp_path / "liaison.yaml"
    resume = write_liaison(out, dcis, idx, nomenclature="2026-08", choix={})
    assert resume == {"sur": 1, "a_verifier": 1, "introuvable": 1, "valide": 0, "propose": 0}
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    assert doc["vidal"]["livraison"] == 999
    assert [d["statut"] for d in doc["dci"]] == ["introuvable", "a_verifier", "sur"]   # à revoir d'abord
    darbe = doc["dci"][1]["composants"][0]
    darbe.update(choix="m1", par="imad", le="2026-12-01")
    inconnu = doc["dci"][0]["composants"][0]
    inconnu.update(choix="aucune", par="imad", le="2026-12-01")
    out.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")

    resume = write_liaison(out, dcis, idx, nomenclature="2026-08", choix=load_choices(out))
    assert resume == {"sur": 1, "a_verifier": 0, "introuvable": 0, "valide": 2, "propose": 0}
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    par_dci = {d["dci"]: d for d in doc["dci"]}
    assert par_dci["DARBEPOETIN ALFA"]["composants"][0]["molecule"]["id"] == 600
    assert par_dci["DARBEPOETIN ALFA"]["composants"][0]["par"] == "imad"
    assert par_dci["MOLECULE INVENTEE"]["composants"][0]["molecule"] is None   # « aucune » : pas de molécule VIDAL


def test_choix_invalide_est_refuse(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    out = tmp_path / "liaison.yaml"
    write_liaison(out, {"DARBEPOETIN ALFA": ["12 L 176"]}, idx, nomenclature="2026-08", choix={})
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    doc["dci"][0]["composants"][0].update(choix="m9", par="imad", le="2026-12-01")
    out.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")
    try:
        write_liaison(out, {"DARBEPOETIN ALFA": ["12 L 176"]}, idx, nomenclature="2026-08", choix=load_choices(out))
    except ValueError as e:
        assert "m9" in str(e)
    else:
        raise AssertionError("choix m9 accepté")


def test_cli_vidal_lier(tmp_path):
    v = vidal_db(tmp_path / "v.db")
    n = nomenclature_db(tmp_path / "n.sqlite", [("13 A 001", "AMOXICILLINE/ACIDE CLAVULANIQUE"),
                                                 ("13 A 001", "AMOXICILLINE/ACIDE CLAVULANIQUE"),
                                                 ("12 L 176", "DARBEPOETIN ALFA"), ("12 L 175", "DARBEPOETINE ALFA")])
    out = tmp_path / "liaison.yaml"
    r = CliRunner().invoke(app, ["vidal", "lier", "--vidal", str(v), "--nomenclature", str(n), "--sortie", str(out)])
    assert r.exit_code == 0, r.output
    assert "3 DCI" in r.output and "à vérifier : 1" in r.output
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    assert doc["nomenclature"] == "2026-08"
    assert (tmp_path / "liaison-a-verifier.txt").read_text(encoding="utf-8").startswith("DARBEPOETIN ALFA |")


def test_proposition_de_claude_ne_vaut_pas_validation(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    out = tmp_path / "liaison.yaml"
    dcis = {"DARBEPOETIN ALFA": ["12 L 176"]}
    write_liaison(out, dcis, idx, nomenclature="2026-08", choix={})
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    doc["dci"][0]["composants"][0].update(choix="m1", par="claude (proposition)", le="2026-12-01",
                                          raison="forme anglaise de darbépoétine")
    out.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")
    resume = write_liaison(out, dcis, idx, nomenclature="2026-08", choix=load_choices(out))
    assert resume["propose"] == 1 and resume["valide"] == 0
    comp = yaml.safe_load(out.read_text(encoding="utf-8"))["dci"][0]["composants"][0]
    assert comp["statut"] == "propose" and comp["raison"] == "forme anglaise de darbépoétine"


def test_choix_a_plusieurs_molecules(tmp_path):
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    out = tmp_path / "liaison.yaml"
    dcis = {"MOLECULE INVENTEE": ["99 Z 001"]}
    write_liaison(out, dcis, idx, nomenclature="2026-08", choix={})
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    doc["dci"][0]["composants"][0].update(choix="310+400", par="imad", le="2026-12-01")
    out.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")
    write_liaison(out, dcis, idx, nomenclature="2026-08", choix=load_choices(out))
    comp = yaml.safe_load(out.read_text(encoding="utf-8"))["dci"][0]["composants"][0]
    assert comp["molecule"]["id"] == 310 and comp["autres_molecules"] == [{"id": 400, "nom": "acide clavulanique"}]


def _liaison_avec_propositions(tmp_path):
    """Trois propositions de Claude : une liaison simple (4), une « aucune » (3), une à vérifier en priorité (1)."""
    idx = VidalIndex.load(vidal_db(tmp_path / "v.db"))
    out = tmp_path / "liaison.yaml"
    dcis = {"DARBEPOETIN ALFA": ["12 L 176"], "MOLECULE INVENTEE": ["99 Z 001"], "AMOXICILINE": ["13 A 002"]}
    write_liaison(out, dcis, idx, nomenclature="2026-08", choix={})
    doc = yaml.safe_load(out.read_text(encoding="utf-8"))
    par_dci = {d["dci"]: d for d in doc["dci"]}
    claude = dict(par="claude (proposition)", le="2026-12-01")
    par_dci["DARBEPOETIN ALFA"]["composants"][0].update(choix="m1", raison="forme anglaise", **claude)
    par_dci["MOLECULE INVENTEE"]["composants"][0].update(choix="aucune", raison="absent de VIDAL", **claude)
    par_dci["AMOXICILINE"]["composants"][0].update(choix="m1", raison="coquille — à confirmer", **claude)
    out.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")
    write_liaison(out, dcis, idx, nomenclature="2026-08", choix=load_choices(out))
    return idx, out, dcis


def test_priorites_de_revue(tmp_path):
    from synapse_admin.vidal_link import ecrire_revue
    _, out, _ = _liaison_avec_propositions(tmp_path)
    lignes = ecrire_revue(out, tmp_path / "revue.tsv")
    assert sorted((l["priorite"], l["composant"]) for l in lignes) == [
        (1, "AMOXICILINE"), (3, "MOLECULE INVENTEE"), (4, "DARBEPOETIN ALFA")]
    assert (tmp_path / "revue.tsv").read_text(encoding="utf-8").splitlines()[1].startswith("1\t")


def test_valider_en_masse_par_priorite(tmp_path):
    from synapse_admin.vidal_link import valider
    idx, out, dcis = _liaison_avec_propositions(tmp_path)
    assert valider(out, par="MAHAYA Imad", le="2026-12-02", priorites={3, 4}, simulation=True) == 2
    assert "MAHAYA" not in out.read_text(encoding="utf-8")                          # simulation : rien d'écrit
    assert valider(out, par="MAHAYA Imad", le="2026-12-02", priorites={3, 4}) == 2
    resume = write_liaison(out, dcis, idx, nomenclature="2026-08", choix=load_choices(out))
    assert resume["valide"] == 2 and resume["propose"] == 1                         # la priorité 1 reste à relire
    assert out.read_text(encoding="utf-8").startswith("# Liaison")                  # en-tête conservé


def test_valider_un_composant_precis_et_refus_de_signer_claude(tmp_path):
    import pytest
    from synapse_admin.vidal_link import valider
    _, out, _ = _liaison_avec_propositions(tmp_path)
    assert valider(out, par="MAHAYA Imad", le="2026-12-02", composants={"AMOXICILINE"}) == 1
    with pytest.raises(ValueError):
        valider(out, par="claude", le="2026-12-02", priorites={4})


def test_cli_vidal_valider(tmp_path):
    _, out, _ = _liaison_avec_propositions(tmp_path)
    r = CliRunner().invoke(app, ["vidal", "valider", "--fichier", str(out), "--par", "MAHAYA Imad", "--priorite", "4"])
    assert r.exit_code == 0, r.output
    assert "1 proposition(s) validée(s)" in r.output
    r = CliRunner().invoke(app, ["vidal", "revue", "--fichier", str(out)])
    assert r.exit_code == 0 and "priorité 1 :    1" in r.output and "priorité 4 :    0" in r.output, r.output
