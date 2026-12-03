import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/data/product.dart';
import 'package:synapse/data/retraits.dart';

import 'fixtures.dart';

void main() {
  late NomenclatureDb db;
  setUp(() => db = NomenclatureDb.open(fixtureDb));
  tearDown(() => db.close());

  test('retirés : du plus récent au plus ancien, sans date à la fin', () {
    final r = retraits(db, ProductStatus.retire);
    expect(r.map((p) => p.marque), ['CETIRIZINE MYLAN', 'CLAMOXYL', 'DIAFORMINE', 'POLIVIT', 'PARALGAN']);
    expect(r.every((p) => p.statut == ProductStatus.retire), isTrue);
  });

  test('non renouvelés : par marque', () {
    expect(retraits(db, ProductStatus.nonRenouvele).map((p) => p.marque), ['ARTIZ', 'DOLKA', 'PROFENID']);
  });

  test('comptes par statut', () {
    expect(compteRetraits(db), {ProductStatus.retire: 5, ProductStatus.nonRenouvele: 3});
  });

  test('en vigueur refusé', () {
    expect(() => retraits(db, ProductStatus.enVigueur), throwsArgumentError);
  });
}
