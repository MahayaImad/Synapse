import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/fiche_vidal.dart';
import 'package:synapse/data/question.dart' show NiveauRisque;

/// Réponse au format réel de GET /v1/fiches/{groupe} (générée par l'API sur une fiche fictive).
Map<String, Object?> ficheJson() =>
    jsonDecode(File('test/fixtures/api_fiche.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('lecture : rubriques, lignes, grille grossesse avec niveaux, citation', () {
    final f = FicheVidal.fromJson(ficheJson());
    expect(f.groupe, 6);
    expect(f.citation, startsWith('© VIDAL — fiche VMP 6'));
    final prla = f.rubriques.firstWhere((r) => r.code == 'prla');
    expect(prla.lignes.first.texte, 'Grossesse (mois 1 à 3) : Déconseillé');
    expect(prla.lignes.first.niveau, NiveauRisque.iii);
    final interactions = f.rubriques.firstWhere((r) => r.code == 'int');
    expect(interactions.lignes.map((x) => x.texte), contains('Risques et mécanismes : Risque fictif de somnolence.'));
  });

  test('sans citation VIDAL : réponse refusée (licence)', () {
    expect(() => FicheVidal.fromJson(ficheJson()..['citation'] = 'fiche 6'), throwsA(isA<ApiException>()));
    expect(() => FicheVidal.fromJson(ficheJson()..['rubriques'] = 'x'), throwsA(isA<ApiException>()));
  });
}
