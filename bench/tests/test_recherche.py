"""Mode sans modèle : la recherche seule, à partir des lignes telles que lues par le pharmacien (champ `lu`).
Nomenclature embarquée réelle (données publiques) ; ordonnances FICTIVES."""
import pytest
from synapse_admin.lecture import IndexNomenclature

from synapse_bench.dataset import Attendu, Ordonnance, load
from synapse_bench.recherche import juste, mesurer, synthese_recherche

DOLIPRANE_1000 = "50e89ba8-0e6f-4ca1-ae51-e1ac1be54565"  # DOLIPRANE 1000MG (nomenclature 2026-08)


@pytest.fixture(scope="module")
def index():
    from conftest import NOMENCLATURE
    return IndexNomenclature.depuis(NOMENCLATURE)


def a(lu, *, produit_id=None, marque="", dosage=None, forme=None, ecrit_en="marque", code_dci=None, **kw):
    return Attendu(produit_id, marque, dosage, forme, {}, ecrit_en=ecrit_en, code_dci=code_dci, lu=lu, **kw)


def ordo(tmp_path, lignes, typ="manuscrite"):
    img = tmp_path / "ORD.png"
    img.write_bytes(b"")
    return Ordonnance("ORD", img, typ, [], None, lignes)


def test_marque_juste_par_identifiant(index):
    r = index.produits(next(n for n in index.noms.exacts("DOLIPRANE")))
    doli = [p for p in r if p.id == DOLIPRANE_1000]
    assert juste(a("x", produit_id=DOLIPRANE_1000, marque="DOLIPRANE"), doli)
    assert not juste(a("x", produit_id="autre", marque="DOLIPRANE"), doli)


def test_dci_juste_par_groupe_code_dosage_forme(index):
    omep = [p for p in index.produits(next(n for n in index.noms.exacts("OMEPRAZOLE"))) if p.dosage == "20MG"]
    code = omep[0].code_dci
    assert juste(a("x", ecrit_en="dci", marque="OMEPRAZOLE", dosage="20 mg", code_dci=code), omep)
    assert not juste(a("x", ecrit_en="dci", marque="OMEPRAZOLE", dosage="40 mg", code_dci=code), omep)


def test_mesure_sans_modele(tmp_path, index):
    lignes = [
        a("DOLIPRANE 1000 mg cp", produit_id=DOLIPRANE_1000, marque="DOLIPRANE", dosage="1000MG"),
        a("Dolipran 1000", produit_id=DOLIPRANE_1000, marque="DOLIPRANE", dosage="1000MG"),       # une lettre manque
        a("DOLIPRANE 300 mg sachet", produit_id=DOLIPRANE_1000, marque="DOLIPRANE", dosage="1000MG"),  # mal lu
        a("Xyzzyplugh 20", produit_id=DOLIPRANE_1000, marque="DOLIPRANE", dosage="1000MG"),       # rien
        a(None, produit_id=DOLIPRANE_1000, marque="DOLIPRANE"),                                   # non annotée
    ]
    df = mesurer([ordo(tmp_path, lignes)], index)
    assert list(df.verdict) == ["identifie_juste", "a_confirmer", "identifie_faux", "absent", "sans_lecture"]
    assert list(df.present) == [True, True, False, False, False]
    s = synthese_recherche(df)
    assert s.lignes.iloc[0] == 4                  # les lignes sans « lu » ne comptent pas
    assert s.rappel.iloc[0] == 0.5 and s.identifie_faux.iloc[0] == 0.25


def test_annotation_dci_et_lu(tmp_path):
    (tmp_path / "ORD-1.png").write_bytes(b"")
    (tmp_path / "ORD-1.yaml").write_text("""type: manuscrite
masques: [[0, 0, 1, 0.2]]
attendu:
  lignes:
    - ecrit_en: dci
      marque: OMEPRAZOLE
      code_dci: 09 A 044
      dosage: 20MG
      forme: GELULE
      lu: Omeprazole 20 mg gél
      posologie: {dose_par_prise: 1, unite: gélule, frequence: 1/j, duree: null, voie: null}
""", encoding="utf-8")
    ligne = load(tmp_path)[0].lignes[0]
    assert (ligne.ecrit_en, ligne.code_dci, ligne.lu, ligne.produit_id) == ("dci", "09 A 044", "Omeprazole 20 mg gél", None)


def test_annotation_dci_sans_code_refusee(tmp_path):
    (tmp_path / "ORD-1.png").write_bytes(b"")
    (tmp_path / "ORD-1.yaml").write_text("""type: manuscrite
attendu:
  lignes:
    - ecrit_en: dci
      marque: OMEPRAZOLE
""", encoding="utf-8")
    with pytest.raises(ValueError, match="code_dci"):
        load(tmp_path)
