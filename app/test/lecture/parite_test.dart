import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/reconnaissance.dart';

import '../data/fixtures.dart';

/// Même reconnaissance que le backend (backend/src/synapse_admin/lecture.py) : cas générés par
/// backend/scripts/make_app_fixtures.py sur la nomenclature de test.
void main() {
  test('parité avec le backend', () {
    final db = NomenclatureDb.open(fixtureDb);
    addTearDown(db.close);
    final index = IndexNomenclature.depuis(db);
    final ecarts = <String>[];
    for (final c in loadCases('lecture_cases.json')) {
      final r = reconnaitre(c['texte'] as String, index, suite: c['suite'] as String);
      final obtenu = {
        'statut': r.statut.name,
        'type': r.type?.name,
        'nom': r.nom?.nom.cle,
        'score': r.nom == null ? null : double.parse(r.nom!.score.toStringAsFixed(6)),
        'exact': r.nom?.exact,
        'debut': r.nom?.debut,
        'fin': r.nom?.fin,
        'dosage_incoherent': r.dosageIncoherent,
        'forme_incoherente': r.formeIncoherente,
        'propositions': [for (final p in r.propositions) [for (final x in p.produits) x.id]],
      };
      final attendu = {for (final k in obtenu.keys) k: c[k] is int && k == 'score' ? (c[k] as int).toDouble() : c[k]};
      if (obtenu.toString() != attendu.toString()) ecarts.add('« ${c['texte']} » :\n  app     $obtenu\n  backend $attendu');
    }
    expect(ecarts, isEmpty, reason: ecarts.join('\n'));
  });
}
