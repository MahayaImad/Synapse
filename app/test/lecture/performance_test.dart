import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/reconnaissance.dart';

/// Nomenclature réelle embarquée (9 551 produits, données publiques) : index et lecture assez rapides sur téléphone.
void main() {
  test('index en moins de 1,5 s, une ligne en moins de 60 ms (nomenclature complète)', () {
    final db = NomenclatureDb.open('assets/nomenclature/nomenclature.sqlite');
    addTearDown(db.close);
    final sw = Stopwatch()..start();
    final index = IndexNomenclature.depuis(db);
    final construction = sw.elapsed;
    final lignes = [
      'DOLIPRANE 1000 MG COMPRIME 1 cp 3 fois par jour pendant 5 jours',
      'AUGMENTIN 1G/125MG CP 1 cp matin et soir',
      'Amoxicilline 500 mg gélule',
      'CLAMOXIL 1g', 'Docteur Benali Ahmed médecin généraliste', 'Nom : patient âge 34 ans',
      'Paracétamol 500 mg', 'Vitamine C 500', 'SMECTA 1 sachet 3 fois par jour', 'Oméprazole 20 mg gél',
    ];
    var pire = Duration.zero;
    for (final l in lignes) {
      final t = Stopwatch()..start();
      reconnaitre(l, index);
      if (t.elapsed > pire) pire = t.elapsed;
    }
    expect(construction, lessThan(const Duration(milliseconds: 1500)));
    expect(pire, lessThan(const Duration(milliseconds: 60)));
  });
}
