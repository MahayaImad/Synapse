"""Analyse des interactions sur une mini-base FACTICE au schéma VIDAL (aucune donnée VIDAL)."""
import sqlite3
from collections import Counter
from pathlib import Path

import pytest
import yaml
from typer.testing import CliRunner

from synapse_admin.cli import app
from synapse_admin.vidal_analyse import (GRAVITES, IndexGroupes, analyser, publier, voie_de_forme, voies_vidal)

APP_DB = Path(__file__).resolve().parents[2] / "app/assets/nomenclature/nomenclature.sqlite"

MOLECULES = [  # id, nom, sans accent, base
    (310, "amoxicilline", "amoxicilline", 310), (400, "acide clavulanique", "acide clavulanique", 400),
    (51, "acide clavulanique sel de K", "acide clavulanique sel de K", 400), (3112, "salbutamol", "salbutamol", 3112),
    (3114, "salbutamol sulfate", "salbutamol sulfate", 3112), (20, "acide acétylsalicylique", "acide acetylsalicylique", 20),
    (5000, "warfarine", "warfarine", 5000), (5001, "warfarine sodique", "warfarine sodique", 5000),
    (4601, "clarithromycine", "clarithromycine", 4601), (561, "bétaméthasone", "betamethasone", 561),
    (2649, "paracétamol", "paracetamol", 2649),
    (1021, "clomipramine chlorhydrate", "clomipramine chlorhydrate", 1020), (1020, "clomipramine", "clomipramine", 1020),
    (312, "amoxicilline trihydrate", "amoxicilline trihydrate", None),         # base vide dans VIDAL
    (2812, "piroxicam", "piroxicam", 2812),
    (3330, "spironolactone", "spironolactone", 3330),
    (3334, "spironolactone micronisée", "spironolactone micronisee", None),   # base vide dans VIDAL
    (6728, "chlorphénamine", "chlorphenamine", 6728),
    (26, "acide ascorbique", "acide ascorbique", 26),                          # aucun groupe dans la mini-base
]
GROUPES = [  # id, nom, [(molécule, quantité, unité)], classes
    (1, "amoxicilline * 1 g ; voie orale ; cp", [(310, 1, "g")], [101, 900]),
    (2, "acide clavulanique (sel de K) * 125 mg + amoxicilline * 1 g ; voie orale ; pdre p susp buv sach",
     [(51, 125, "mg"), (310, 1, "g")], [101, 900]),
    (3, "salbutamol (sulfate) * 100 µg/dose ; voie inhalée ; susp p inhal", [(3114, 100, "µg")], []),
    (4, "salbutamol (sulfate) * 4 mg ; voie orale ; cp", [(3114, 4, "mg")], [110, 900]),
    (5, "warfarine (sodique) * 5 mg ; voie orale ; cp", [(5001, 5, "mg")], [120, 900]),
    (6, "clarithromycine * 500 mg ; voie orale ; cp", [(4601, 500, "mg")], [130, 131, 900]),
    (7, "acide acétylsalicylique * 100 mg ; voie orale ; cp", [(20, 100, "mg")], [140, 900]),
    (8, "acide acétylsalicylique * 1 g ; voie orale ; cp", [(20, 1, "g")], [140, 141, 900]),
    (9, "bétaméthasone * 0,05 % ; voie cutanée ; crème", [(561, 0.05, "%")], []),
    (10, "bétaméthasone * 2 mg ; voie orale ; cp", [(561, 2, "mg")], [150, 900]),
    (11, "paracétamol * 500 mg ; voie orale ; cp", [(2649, 500, "mg")], [160]),
    (12, "clomipramine (chlorhydrate) * 10 mg ; voie orale ; cp", [(1021, 10, "mg")], [170, 900]),
    (13, "amoxicilline (trihydrate) * 500 mg ; voie orale ; gél", [(312, 500, "mg")], [101, 900]),
    (14, "piroxicam * 20 mg ; voie orale ; gél", [(2812, 20, "mg")], [180, 900, 181]),
    (15, "spironolactone * 75 mg ; voie orale ; cp", [(3330, 75, "mg")], [190, 900]),
    (16, "chlorphénamine * 2 mg + paracétamol * 500 mg ; voie orale ; cp", [(6728, 2, "mg"), (2649, 500, "mg")],
     [160, 200, 900]),
]
CLASSES = {101: "Pénicillines", 110: "Bêta-2 mimétiques (voie orale)", 120: "Antivitamines K",
           130: "Macrolides (sauf spiramycine)", 131: "Inhibiteurs puissants du CYP3A4", 140: "Antiagrégants plaquettaires",
           141: "Acide acétylsalicylique (doses antalgiques)", 150: "Glucocorticoïdes (voie systémique)",
           160: "Paracétamol", 180: "Anti-inflammatoires non stéroïdiens", 190: "Diurétiques épargneurs de potassium",
           200: "Médicaments atropiniques", 181: "Piroxicam (voie orale)", 170: "Antidépresseurs imipraminiques", 900: "Médicaments administrés par voie orale"}
INTERACTIONS = [  # id, classe 1, classe 2, risque, conduite, gravité — écrites dans les deux sens comme VIDAL
    (1, 120, 130, "Augmentation de l'effet de l'antivitamine K et du risque hémorragique.", None, 30),
    (2, 120, 140, "Augmentation du risque hémorragique.", "Contrôle plus fréquent de l'INR.", 20),
    (3, 141, 120, "Majoration du risque hémorragique.", "Ne pas utiliser conjointement.", 40),
]


def vidal_db(path: Path) -> Path:
    c = sqlite3.connect(path)
    c.executescript("""
        CREATE TABLE molecule (moleculeId INT, name VARCHAR, nameWithoutAccent VARCHAR, basemoleculeId INT);
        CREATE TABLE commonnamegroup (commonNameGroupId INT, name VARCHAR);
        CREATE TABLE commonnamegroup_composition (commonNameGroupId INT, moleculeId INT, type INT, perVolume DECIMAL,
                                                  perVolumeUnit VARCHAR, basisOfStrengthMoleculeId INT);
        CREATE TABLE druginteractionclass (druginteractionclassId INT, name VARCHAR);
        CREATE TABLE commonnamegroup_druginteractionclass (drugInteractionClassId INT, commonnamegroupId INT);
        CREATE TABLE interaction (interactionId INT, druginteractionclassId1 INT, druginteractionclassId2 INT,
                                  riskComment TEXT, precautionComment TEXT, severity INT);
        CREATE TABLE database_info (DateOfData VARCHAR, livraisonNumber INT);
        INSERT INTO database_info VALUES ('Novembre 2026', 999);
    """)
    c.executemany("INSERT INTO molecule VALUES (?,?,?,?)", MOLECULES)
    for gid, nom, compo, classes in GROUPES:
        c.execute("INSERT INTO commonnamegroup VALUES (?,?)", (gid, nom))
        c.executemany("INSERT INTO commonnamegroup_composition VALUES (?,?,1,?,?,?)",
                      [(gid, m, q, u, m) for m, q, u in compo])
        c.executemany("INSERT INTO commonnamegroup_druginteractionclass VALUES (?,?)", [(k, gid) for k in classes])
    c.executemany("INSERT INTO druginteractionclass VALUES (?,?)", CLASSES.items())
    for iid, a, b, r, p, s in INTERACTIONS:
        c.execute("INSERT INTO interaction VALUES (?,?,?,?,?,?)", (iid, a, b, r, p, s))
        c.execute("INSERT INTO interaction VALUES (?,?,?,?,?,?)", (iid, b, a, r, p, s))
    c.commit()
    c.close()
    return path


# DCI algérienne → molécules liées (None = « aucune » : absent de VIDAL)
LIAISON = {
    "AMOXICILLINE/ACIDE CLAVULANIQUE": [("AMOXICILLINE", [310]), ("ACIDE CLAVULANIQUE", [400])],
    "WARFARINE": [("WARFARINE", [5000])],
    "CLARITHROMYCINE": [("CLARITHROMYCINE", [4601])],
    "ACIDE ACETYLSALICYLIQUE": [("ACIDE ACETYLSALICYLIQUE", [20])],
    "BETAMETHASONE": [("BETAMETHASONE", [561])],
    "SALBUTAMOL SULFATE EXPRIME EN SALBUTAMOL": [("SALBUTAMOL", [3112])],
    "NIMESULIDE": [("NIMESULIDE", None)],
    "PARACETAMOL/NIMESULIDE": [("PARACETAMOL", [2649]), ("NIMESULIDE", None)],
    "PARACETAMOL": [("PARACETAMOL", [2649])],
    "SALBUTAMOL": [("SALBUTAMOL", [3112])],
    "AMOXICILLINE/PARACETAMOL": [("AMOXICILLINE", [310]), ("PARACETAMOL", [2649])],
    "CLOMIPRAMINE CHLORHYDRATE": [("CLOMIPRAMINE CHLORHYDRATE", [1021])],       # la liaison DCI donne le SEL
    "AMOXICILLINE TRIHYDRATEE": [("AMOXICILLINE TRIHYDRATEE", [312])],
    "PIROXICAM": [("PIROXICAM", [2812])],
    "SPIRONOLACTONE MICRONISEE": [("SPIRONOLACTONE MICRONISEE", [3334])],
    "PARACETAMOL/CHLORPHENAMINE MALEATE/ACIDE ASCORBIQUE": [("PARACETAMOL", [2649]), ("CHLORPHENAMINE MALEATE", [6728]),
                                                            ("ACIDE ASCORBIQUE", [26])],
}
PRODUITS = [  # id, marque, dci, code_dci, dosage, forme
    ("p1", "AUGMENTIN", "AMOXICILLINE/ACIDE CLAVULANIQUE", "13 A 001", "1G/125MG", "PDRE. P. SUSP. BUV. EN SACHET"),
    ("p2", "COUMADINE", "WARFARINE", "06 B 001", "5MG", "COMP. SEC."),
    ("p3", "ZECLAR", "CLARITHROMYCINE", "13 C 001", "500MG", "COMPRIME PELLICULE"),
    ("p4", "KARDEGIC", "ACIDE ACETYLSALICYLIQUE", "06 C 001", "100MG", "COMP."),
    ("p5", "ASPIRINE 500", "ACIDE ACETYLSALICYLIQUE", "03 A 002", "500MG", "COMP."),
    ("p6", "DIPROSONE", "BETAMETHASONE", "07 H 001", "0,05%", "CREME"),
    ("p7", "VENTOLINE", "SALBUTAMOL SULFATE EXPRIME EN SALBUTAMOL", "20 A 001", "100ΜG/DOSE", "AEROSOL"),
    ("p8", "NIMESIL", "NIMESULIDE", "03 B 001", "100MG", "COMP."),
    ("p9", "DOLONIM", "PARACETAMOL/NIMESULIDE", "03 B 002", "500MG/100MG", "COMP."),
    ("p10", "SALBUX", "SALBUTAMOL", "20 A 009", "4MG", "PRESENTATION X"),
    ("p11", "PARALIQ", "PARACETAMOL", "03 A 010", "500MG", "PRESENTATION Y"),
    ("p12", "AMOXIPARA", "AMOXICILLINE/PARACETAMOL", "13 A 099", "500MG/500MG", "COMP."),
    ("p13", "CLONAPRIME", "CLOMIPRAMINE CHLORHYDRATE", "16 A 001", "10MG", "COMPRIME PELLICULE"),
    ("p14", "AMOXIL", "AMOXICILLINE TRIHYDRATEE", "13 A 003", "500MG", "GLES."),
    ("p15", "FELDENE", "PIROXICAM", "03 C 001", "20MG", "SUPPO."),
    ("p16", "ALDACTONE", "SPIRONOLACTONE MICRONISEE", "06 D 001", "75MG", "COMPRIME PELLICULE SECABLE"),
    ("p17", "NOFEB", "PARACETAMOL/CHLORPHENAMINE MALEATE/ACIDE ASCORBIQUE", "22 A 001", "240MG/3,2MG/100MG", "GLES."),
]


def liaison_yaml(path: Path) -> Path:
    dci = []
    for nom, comps in LIAISON.items():
        cs = []
        for texte, mols in comps:
            mol = {"id": mols[0], "nom": texte.lower()} if mols else None
            cs.append({"texte": texte, "statut": "valide" if mols is None else "sur", "molecule": mol})
        dci.append({"dci": nom, "codes_dci": [], "statut": "sur", "composants": cs})
    path.write_text(yaml.safe_dump({"vidal": {}, "nomenclature": "2026-08", "dci": dci}, allow_unicode=True),
                    encoding="utf-8")
    return path


def nomenclature_db(path: Path) -> Path:
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE produit (id TEXT, marque TEXT, dci TEXT, code_dci TEXT, dosage TEXT, forme TEXT, statut TEXT)")
    c.executemany("INSERT INTO produit VALUES (?,?,?,?,?,?,'en_vigueur')", PRODUITS)
    c.execute("CREATE TABLE meta (key TEXT, value TEXT)")
    c.execute("INSERT INTO meta VALUES ('version', '2026-08')")
    c.commit()
    c.close()
    return path


@pytest.fixture
def base(tmp_path):
    sortie = tmp_path / "analyse.sqlite"
    resume = publier(vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"),
                     liaison_yaml(tmp_path / "liaison.yaml"), tmp_path / "decisions.yaml", sortie)
    return sortie, resume


# --- Voies ------------------------------------------------------------------------------------------------------

@pytest.mark.parametrize("forme, voie", [
    ("COMP.", "orale"), ("COMPRIME PELLICULE SECABLE", "orale"), ("GLES.", "orale"), ("SIROP", "orale"),
    ("PDRE. P. SUSP. BUV. EN SACHET", "orale"), ("SOL.INJ.", "parenterale"), ("PDRE.SOL.INJ.", "parenterale"),
    ("SOLUTION INJECTABLE EN SERINGUE PRE-REMPLIE", "parenterale"), ("COLLYRE EN SOLUTION", "ophtalmique"),
    ("COLLY.", "ophtalmique"), ("CREME DERMIQUE", "cutanee"), ("PDE.", "cutanee"), ("SUPPO.", "rectale"),
    ("SUPP0.", "rectale"), ("AEROSOL", "inhalee"), ("SOL.NAS.", "nasale"), ("COMPRIME VAGINAL", "vaginale"),
    ("DISPOSITIF TRANSDERMIQUE", "transdermique"), ("COMP.SUB-LING.", "sublinguale"), ("SOL.BAIN.BOUCHE", "buccale"), ("COMRPIME", "orale"),
    ("GEL", "cutanee"), ("SOL.", "cutanee"), ("P.M.", "cutanee"), ("FORME", "orale"), ("SPRAY", "buccale"),
    ("FLACON", "parenterale"), ("", None),
])
def test_voie_de_forme(forme, voie):
    assert voie_de_forme(forme) == voie


def test_voies_vidal():
    assert voies_vidal("amoxicilline * 1 g ; voie orale ; cp") == {"orale"}
    assert voies_vidal("x * 1 mg ; voie orale + voie parentérale ; sol") == {"orale", "parenterale"}
    assert voies_vidal("x * 1 mg ; voie sous-cutanée ; sol inj") == {"parenterale"}


@pytest.mark.skipif(not APP_DB.exists(), reason="nomenclature de l'app absente")
def test_formes_reelles_au_plus_2_inconnues():
    c = sqlite3.connect(APP_DB)
    formes = {f for (f,) in c.execute("SELECT DISTINCT forme FROM produit")}
    inconnues = [f for f in formes if voie_de_forme(f) is None]
    assert len(inconnues) <= 2, sorted(inconnues)      # forme vide et « --- » (eau ppi, poches de sang)


# --- Index et liaison -------------------------------------------------------------------------------------------

def test_index_dedoublonne_les_interactions(tmp_path):
    idx = IndexGroupes.load(vidal_db(tmp_path / "v.db"))
    assert len(idx.interactions) == 3                                    # 6 lignes VIDAL, 3 couples
    assert idx.groupes[5].molecules == frozenset({5000})                 # sel → molécule de base
    assert idx.info == {"date": "Novembre 2026", "livraison": 999}


def test_publication_statuts(base):
    sortie, resume = base
    c = sqlite3.connect(sortie)
    p = {r[0]: r[1:] for r in c.execute("SELECT id, voie, statut, methode, couverture, non_couverts FROM produit")}
    assert p["p1"][:4] == ("orale", "sur", "composition", "complet")           # sel de K → acide clavulanique
    assert p["p2"][1:3] == ("sur", "composition")                              # warfarine sodique → warfarine
    assert p["p4"][1:3] == ("sur", "dosage")                                    # 100 mg départage 7 / 8
    assert p["p5"][1:3] == ("a_verifier", "union")                              # 500 mg : ni 100 mg ni 1 g
    assert p["p6"][0] == "cutanee" and p["p6"][3] == "complet"                  # crème : groupe sans classe
    assert p["p7"][:3] == ("inhalee", "sur", "composition")
    assert p["p8"][3:] == ("aucun", "NIMESULIDE")
    assert p["p9"][2:] == ("composants", "partiel", "NIMESULIDE")
    assert p["p10"][1:3] == ("a_verifier", "voie_inconnue")                     # orale ou inhalée ?
    assert p["p11"][:3] == ("orale", "sur", "voie_unique")                      # voie inconnue : un seul groupe, oral
    assert p["p12"][1:3] == ("sur", "composants")
    classes = lambda pid: {k for (k,) in c.execute("SELECT classe_id FROM produit_classe WHERE produit_id=?", (pid,))}
    assert classes("p5") == {140, 141, 900}
    assert classes("p12") == {101, 160, 900}
    assert resume["produits"] == 17 and resume["a_verifier"] == 4
    meta = dict(c.execute("SELECT cle, valeur FROM meta"))
    assert meta["vidal_livraison"] == "999" and meta["nomenclature"] == "2026-08"
    assert (sortie.parent / "produits-a-verifier.tsv").read_text(encoding="utf-8").count("\n") == 5


def test_decision_administrateur(tmp_path):
    dec = tmp_path / "decisions.yaml"
    dec.write_text(yaml.safe_dump({"produits": {"03 A 002|500MG|COMP.": {
        "groupes": [8], "par": "MAHAYA Imad", "le": "2026-12-02", "raison": "aspirine 500 mg : doses antalgiques"}}},
        allow_unicode=True), encoding="utf-8")
    sortie = tmp_path / "a.sqlite"
    publier(vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"), liaison_yaml(tmp_path / "l.yaml"),
            dec, sortie)
    c = sqlite3.connect(sortie)
    assert c.execute("SELECT statut, methode FROM produit WHERE id='p5'").fetchone() == ("valide", "decision")


# --- Analyse -----------------------------------------------------------------------------------------------------

def test_alerte_sourcee_et_dedoublonnee(base):
    sortie, _ = base
    a = analyser(sortie, ["p2", "p3"])
    assert len(a.alertes) == 1
    al = a.alertes[0]
    assert (al.gravite, al.libelle) == (30, "association déconseillée")
    assert {al.produit_a, al.produit_b} == {"p2", "p3"}
    assert set(al.classes) == {"Antivitamines K", "Macrolides (sauf spiramycine)"}
    assert "VIDAL Novembre 2026" in al.source and "999" in al.source and "2026-08" in al.source
    assert GRAVITES[40] == "contre-indication"


def test_tri_par_gravite_et_liaison_a_verifier_signalee(base):
    sortie, _ = base
    a = analyser(sortie, ["p2", "p5"])
    assert [al.gravite for al in a.alertes] == [40, 20]
    assert all(al.liaison_a_verifier for al in a.alertes)                      # p5 est « à vérifier »


def test_non_verifiables_et_inconnus(base):
    sortie, _ = base
    a = analyser(sortie, ["p2", "p8", "p9", "zzz"])
    assert a.alertes == []
    assert {n.produit for n in a.non_verifiables} == {"p8", "p9"}
    assert next(n for n in a.non_verifiables if n.produit == "p9").manquants == ["NIMESULIDE"]
    assert a.inconnus == ["zzz"]


def test_pas_d_alerte_sans_interaction(base):
    sortie, _ = base
    assert analyser(sortie, ["p1", "p2"]).alertes == []
    assert analyser(sortie, ["p2", "p2"]).alertes == []                         # même produit deux fois


def test_cli_publier_et_analyser(tmp_path):
    v, n, l = vidal_db(tmp_path / "v.db"), nomenclature_db(tmp_path / "n.sqlite"), liaison_yaml(tmp_path / "l.yaml")
    sortie = tmp_path / "analyse.sqlite"
    r = CliRunner().invoke(app, ["vidal", "publier", "--vidal", str(v), "--nomenclature", str(n), "--liaison", str(l),
                                 "--sortie", str(sortie)])
    assert r.exit_code == 0, r.output
    assert "17 produits" in r.output
    r = CliRunner().invoke(app, ["analyse", "p2", "p3", "p8", "--base", str(sortie)])
    assert r.exit_code == 0, r.output
    assert "ASSOCIATION DÉCONSEILLÉE" in r.output and "COUMADINE" in r.output and "ZECLAR" in r.output
    assert "NIMESIL" in r.output and "non vérifiable" in r.output


def test_liaison_a_verifier_sans_classe_est_non_verifiable(base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    c.execute("DELETE FROM produit_classe WHERE produit_id='p10'")          # « à vérifier » resté sans classe
    c.commit()
    c.close()
    a = analyser(sortie, ["p2", "p10"])
    assert [n.produit for n in a.non_verifiables] == ["p10"]


def test_cli_analyse_detail(base):
    sortie, _ = base
    r = CliRunner().invoke(app, ["analyse", "p2", "p3", "--base", str(sortie), "--detail"])
    assert r.exit_code == 0, r.output
    assert "liaison sur (composition)" in r.output and "Antivitamines K" in r.output


def test_sel_de_la_liaison_ramene_a_la_base(base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    p = {r[0]: r[1:] for r in c.execute("SELECT id, statut, methode FROM produit")}
    assert p["p13"] == ("sur", "composition")          # clomipramine chlorhydrate → clomipramine
    assert p["p14"] == ("sur", "composition")          # amoxicilline trihydrate (base vide) → amoxicilline par le nom


def test_voie_equivalente_sans_les_classes_d_une_autre_voie(base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    assert c.execute("SELECT voie, statut, methode FROM produit WHERE id='p15'").fetchone() == (
        "rectale", "a_verifier", "voie_equivalente")
    classes = {k for (k,) in c.execute("SELECT classe_id FROM produit_classe WHERE produit_id='p15'")}
    assert classes == {180}                 # ni « par voie orale » (900) ni « Piroxicam (voie orale) » (181)


def test_classe_compatible():
    from synapse_admin.vidal_analyse import classe_compatible
    assert classe_compatible("Anti-inflammatoires non stéroïdiens", "rectale")
    assert not classe_compatible("Médicaments administrés par voie orale", "rectale")
    assert classe_compatible("Phénytoïne (voie systémique)", "rectale")
    assert classe_compatible("Sympathomimétiques alpha et bêta (voie IM et IV)", "parenterale")
    assert not classe_compatible("Sympathomimétiques alpha et bêta (voie IM et IV)", "dentaire")
    assert classe_compatible("Adrénaline (voie bucco-dentaire et sous-cutanée)", "dentaire")


def test_micronisee_et_molecule_seulement_en_association(base):
    sortie, _ = base
    c = sqlite3.connect(sortie)
    assert c.execute("SELECT statut, methode FROM produit WHERE id='p16'").fetchone() == ("sur", "composition")
    assert c.execute("SELECT statut, methode FROM produit WHERE id='p17'").fetchone() == (
        "a_verifier", "composants_approches")
    classes = {k for (k,) in c.execute("SELECT classe_id FROM produit_classe WHERE produit_id='p17'")}
    assert {160, 200} <= classes          # paracétamol seul + classes de la chlorphénamine (vue en association)


def test_libelles_de_gravite_confirmes_par_vidal_mobile():
    # Confirmé le 2026-12-02 dans l'app VIDAL Mobile : LOMAC + PLAVIX (20) = « précaution d'emploi » ;
    # ALDACTONE + TRIATEC (20 + 10) = « précaution d'emploi » + « à prendre en compte » ; codes 30/40 cohérents
    # avec les textes (« ne pas utiliser conjointement », thésaurus).
    assert GRAVITES == {40: "contre-indication", 30: "association déconseillée", 20: "précaution d'emploi",
                        10: "à prendre en compte"}


def test_voie_corrigee_par_la_dci():
    from synapse_admin.vidal_analyse import voie_de_produit
    assert voie_de_produit("GEL", "LIDOCAINE VISQUEUSE") == "buccale"
    assert voie_de_produit("GEL", "ADAPALENE") == "cutanee"
    assert voie_de_produit("SOL.", "CONCENTRE ACIDE POUR HEMODIALYSE") == "parenterale"
    assert voie_de_produit("PDRE", "LAIT SPECIAL PREMATURES") == "orale"
    assert voie_de_produit("PDRE", "EXTRAIT DE CENTELLA ASIATICA") == "cutanee"
