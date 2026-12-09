import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/conseils.dart';

/// Réponse réelle de POST /v1/conseils (fiche FICTIVE ; voir backend/tests/test_vidal_conseils.py).
final fixture = jsonDecode(File('test/fixtures/api_conseils.json').readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> copie() => jsonDecode(jsonEncode(fixture['reponse'])) as Map<String, dynamic>;

void main() {
  test('lecture de la réponse réelle', () {
    final r = ResultatConseils.fromJson(fixture['reponse']);
    expect(r.produits.map((p) => p.marque), ['ZECLAR', 'PARALIQ', 'COUMADINE']);
    final c = r.produits.first.conseils.single;
    expect((c.theme, c.aValider), (ThemeConseil.prise, true));
    expect(c.texteAr, isNotEmpty);
    expect(c.sources.single.texte, 'Administrer au cours du repas');
    expect(c.sources.single.rubriqueTitre, 'Modalités d\'administration du traitement');
    expect(r.produits.last.conseils, isEmpty);
    expect(r.inconnus, ['zzz']);
    expect(r.aValider, isTrue);
    expect(r.source, startsWith('© VIDAL'));
  });

  test('lecture stricte ; thème inconnu ignoré', () {
    final sansCitation = copie();
    (((sansCitation['produits'] as List).first as Map)['conseils'] as List).first['sources'][0]['citation'] = 'VMP 6';
    expect(() => ResultatConseils.fromJson(sansCitation), throwsA(isA<ApiException>()));
    expect(() => ResultatConseils.fromJson({'produits': []}), throwsA(isA<ApiException>()));
    final theme = copie();
    (((theme['produits'] as List).first as Map)['conseils'] as List).first['theme'] = 'nouveau';
    expect(ResultatConseils.fromJson(theme).produits.first.conseils, isEmpty);
  });
}
