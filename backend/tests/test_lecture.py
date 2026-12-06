"""Reconnaissance des lignes d'ordonnance (portage de l'app ; nomenclature de test FICTIVE)."""
import subprocess
import sys
from pathlib import Path

import pytest

from synapse_admin.lecture import (
    FamilleForme,
    IndexNomenclature,
    StatutLigne,
    TypeNom,
    cle_nom,
    famille_de_forme,
    forme_compatible,
    formes_dans_texte,
    meme_dosage,
    quantites,
    reconnaitre,
)

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "make_app_fixtures.py"


@pytest.fixture(scope="module")
def index(tmp_path_factory):
    out = tmp_path_factory.mktemp("fixtures")
    subprocess.run([sys.executable, str(SCRIPT), str(out)], check=True, capture_output=True)
    return IndexNomenclature.depuis(out / "nomenclature-test.sqlite")


def test_normalisation():
    assert famille_de_forme("COMP. PELLI. SEC.") == FamilleForme.comprime
    assert famille_de_forme("POUDRE POUR SOLUTION BUVABLE EN SACHET DOSE") == FamilleForme.sachet
    assert formes_dans_texte("Oméprazole 20 mg gél.") == {FamilleForme.gelule}
    assert formes_dans_texte("Voltarene gel") == set()
    assert forme_compatible({FamilleForme.sachet}, "POUDRE POUR SOLUTION BUVABLE")
    assert [(q.valeur, q.unite) for q in quantites("Augmentin 1 g / 125 mg")] == [(1000.0, "MG"), (125.0, "MG")]
    assert [(q.valeur, q.unite) for q in quantites("50ΜG/DOSE")] == [(0.05, "MG")]
    assert quantites("Amoxil 500 gél.") == []
    assert meme_dosage(quantites("1G/125MG"), quantites("1000 mg / 125 mg"))
    assert cle_nom("Amoxicilline / Acide clavulanique") == "AMOXICILLINE ACIDE CLAVULANIQUE"


def test_marque_identifiee_et_produit_exact(index):
    r = reconnaitre("DOLIPRANE 1G CP", index)
    assert (r.statut, r.type, r.produit.dosage) == (StatutLigne.identifiee, TypeNom.marque, "1G")


def test_dci_groupe_jamais_une_marque(index):
    r = reconnaitre("Amoxicilline 500 mg gélule", index)
    assert (r.statut, r.type, r.produit) == (StatutLigne.identifiee, TypeNom.dci, None)
    assert {p.marque for p in r.propositions[0].produits} == {"AMOXIL", "HICONCIL"}


def test_doute_a_confirmer_jamais_identifie(index):
    assert reconnaitre("Dolipran 1g", index).statut == StatutLigne.a_confirmer
    assert reconnaitre("DOLIPRANE 2 g cp", index).dosage_incoherent


def test_association_dans_un_autre_ordre(index):
    r = reconnaitre("codeine + paracetamol 500mg/30mg", index)
    assert (r.statut, r.nom.nom.cle) == (StatutLigne.identifiee, "PARACETAMOL CODEINE")


def test_en_tete_ignore(index):
    assert reconnaitre("Docteur Benali, médecin généraliste", index).statut == StatutLigne.incertaine
