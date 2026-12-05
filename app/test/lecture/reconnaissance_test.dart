import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/appariement.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/reconnaissance.dart';

void main() {
  late NomenclatureDb db;
  late IndexNomenclature index;
  setUpAll(() {
    db = NomenclatureDb.open('test/fixtures/nomenclature-test.sqlite');
    index = IndexNomenclature.depuis(db);
  });
  tearDownAll(() => db.close());

  LigneReconnue lire(String t) => reconnaitre(t, index);
  List<String> marques(Proposition p) => [for (final x in p.produits) x.marque];

  group('écrit en nom commercial', () {
    test('marque, dosage et forme : identifiée, produit exact', () {
      final r = lire('DOLIPRANE 1G CP');
      expect((r.statut, r.type), (StatutLigne.identifiee, TypeNom.marque));
      expect(r.propositions.first.produits.single.dosage, '1G');
    });

    test('confusion de lecture seulement : identifiée', () {
      expect(lire('D0LIPRANE 1G').statut, StatutLigne.identifiee);
    });

    test('marque à une seule présentation, sans dosage écrit : identifiée', () {
      final r = lire('Amoxil 1 gélule 3 fois par jour');
      expect(r.statut, StatutLigne.identifiee);
      expect(marques(r.propositions.first), ['AMOXIL']);
    });

    test('plusieurs dosages, aucun écrit : à confirmer, chaque présentation proposée', () {
      final r = lire('DOLIPRANE comprimé');
      expect(r.statut, StatutLigne.aConfirmer);
      expect([for (final p in r.propositions) p.produits.first.dosage], containsAll(['1G', '500MG']));
    });

    test('dosage absent de la nomenclature : à confirmer, présentations de la marque proposées', () {
      final r = lire('DOLIPRANE 2 g cp');
      expect(r.statut, StatutLigne.aConfirmer);
      expect(r.dosageIncoherent, isTrue);
      expect(r.propositions, hasLength(2));
    });

    test('la forme écrite départage : sirop', () {
      final r = lire('Cetiripex sirop 5 ml le soir');
      expect(r.statut, StatutLigne.identifiee);
      expect(r.propositions.first.produits.single.forme, 'SOLUTION BUVABLE');
    });

    test('une lettre fausse : à confirmer, jamais identifiée', () {
      final r = lire('Dolipran 1g');
      expect(r.statut, StatutLigne.aConfirmer);
      expect(r.propositions.first.produits.first.marque, 'DOLIPRANE');
    });

    test('marque génériques « DCI + laboratoire » : marque, même retirée', () {
      final r = lire('CETIRIZINE MYLAN 10 mg');
      expect((r.statut, r.type), (StatutLigne.identifiee, TypeNom.marque));
    });
  });

  group('écrit en DCI', () {
    test('DCI, dosage et forme : groupe identifié, produits en vigueur d\'abord, jamais une marque choisie', () {
      final r = lire('Amoxicilline 500 mg gélule');
      expect((r.statut, r.type), (StatutLigne.identifiee, TypeNom.dci));
      expect(r.propositions, hasLength(1));
      expect(marques(r.propositions.single), unorderedEquals(['AMOXIL', 'HICONCIL']));
      expect(r.produit, isNull); // le pharmacien choisit le produit délivré
    });

    test('le dosage suffit quand il ne laisse qu\'un groupe', () {
      expect(lire('Amoxicilline 500mg').statut, StatutLigne.identifiee);
    });

    test('DCI seule : à confirmer, un groupe par dosage et forme', () {
      final r = lire('Amoxicilline');
      expect(r.statut, StatutLigne.aConfirmer);
      expect(r.propositions.length, 3);
    });

    test('DCI écrite sans le sel (« amlodipine » pour « AMLODIPINE BESILATE »)', () {
      final r = lire('Amlodipine 5 mg');
      expect((r.statut, r.type), (StatutLigne.identifiee, TypeNom.dci));
      expect(marques(r.propositions.single), unorderedEquals(['AMLOR', 'AMLODIPINE SAIDAL']));
    });

    test('produits retirés en dernier dans le groupe', () {
      final r = lire('Paracétamol 1 g comprimé');
      expect(r.statut, StatutLigne.identifiee);
      expect(marques(r.propositions.single).last, 'PARALGAN');
    });
  });

  test('nombre nu après le nom : dosage (« Doliprane 1000 »), pas un nombre de prises', () {
    expect(lire('Doliprane 1000').statut, StatutLigne.identifiee);
    expect(lire('Doliprane 500 : 2 cp 3 fois par jour').propositions.first.dosage, '500MG');
  });

  test('aucun nom reconnu : incertaine, sans proposition', () {
    final r = lire('Docteur Ahmed, cabinet médical');
    expect(r.statut, StatutLigne.incertaine);
    expect(r.propositions, isEmpty);
  });
}
