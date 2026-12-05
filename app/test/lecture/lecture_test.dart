import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/lecture.dart';
import 'package:synapse/lecture/reconnaissance.dart';

/// Ordonnances imprimées FICTIVES, telles que la lecture de texte les rend (une ligne = texte + cadre en pixels).
LigneTexte l(String t, double x, double y, {double w = 300, double h = 20}) => LigneTexte(t, Rect.fromLTWH(x, y, w, h));

void main() {
  late NomenclatureDb db;
  late IndexNomenclature index;
  setUpAll(() {
    db = NomenclatureDb.open('test/fixtures/nomenclature-test.sqlite');
    index = IndexNomenclature.depuis(db);
  });
  tearDownAll(() => db.close());

  test('en-tête ignoré, une ligne par médicament, posologie rattachée', () {
    final lignes = lireOrdonnance([
      l('Dr Karim BENALI', 40, 20),
      l('Médecine générale', 40, 45),
      l('Batna, le 05/12/2026', 400, 80),
      l('Nom : X X   Âge : 34 ans', 40, 110),
      l('ORDONNANCE', 200, 150),
      l('1) DOLIPRANE 1G CP', 40, 200),
      l('1 cp 3 fois par jour pendant 5 jours', 60, 225),
      l('2) Amoxicilline 500 mg gélule', 40, 270),
      l('1 gélule matin, midi et soir pendant 7 jours', 60, 295),
      l('QSP 7 jours', 60, 320),
      l('Signature', 400, 600),
    ], index);
    expect(lignes, hasLength(2));
    expect(lignes[0].reconnue.statut, StatutLigne.identifiee);
    expect(lignes[0].posologie, '1 cp 3 fois par jour pendant 5 jours');
    expect(lignes[1].reconnue.propositions.single.produits.map((p) => p.marque), containsAll(['AMOXIL', 'HICONCIL']));
    expect(lignes[1].posologie, '1 gélule matin, midi et soir pendant 7 jours · QSP 7 jours');
    // cadre : la ligne du médicament et sa posologie (pour le découpage de l'image)
    expect(lignes[1].cadre.top, 270);
    expect(lignes[1].cadre.bottom, 340);
  });

  test('produit et posologie sur la même rangée (deux colonnes) : fusionnés de gauche à droite', () {
    final lignes = lireOrdonnance([
      l('1 cp le soir', 380, 202, w: 150),
      l('AMLOR 5 mg comprimé', 40, 200, w: 250),
      l('CETIRIPEX 10 mg', 40, 240, w: 250),
      l('1 cp le soir si besoin', 380, 241, w: 150),
    ], index);
    expect(lignes.map((x) => x.reconnue.texte), ['AMLOR 5 mg comprimé 1 cp le soir', 'CETIRIPEX 10 mg 1 cp le soir si besoin']);
    expect(lignes.every((x) => x.reconnue.statut == StatutLigne.identifiee), isTrue);
  });

  test('la forme écrite sur la ligne de posologie départage (« 5 ml de sirop »)', () {
    final lignes = lireOrdonnance([l('CETIRIPEX', 40, 200), l('5 ml de sirop le soir', 60, 225)], index);
    expect(lignes.single.reconnue.statut, StatutLigne.identifiee);
    expect(lignes.single.reconnue.propositions.single.forme, 'SOLUTION BUVABLE');
  });

  test('une ligne éloignée sans médicament n\'est pas une posologie', () {
    final lignes = lireOrdonnance([l('DOLIPRANE 1G', 40, 200), l('Cachet du médecin', 40, 500)], index);
    expect(lignes.single.posologie, isEmpty);
  });

  test('aucune ligne reconnue : liste vide', () {
    expect(lireOrdonnance([l('Facture n° 12', 40, 20)], index), isEmpty);
  });
}
