import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/effets.dart';

/// Réponse réelle de POST /v1/effets sur la mini-base factice du backend (voir backend/tests/test_vidal_effets.py).
final fixture = jsonDecode(File('test/fixtures/api_effets.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  final r = ResultatEffets.fromJson(fixture['reponse']);

  List<String> noms(VueEffets v) => [for (final a in v.appareils) '${a.nom}:${a.effets.length}'];

  group('lecture', () {
    test('réponse réelle', () {
      expect(r.produits.map((p) => p.marque), ['COUMADINE', 'ZECLAR', 'KARDEGIC', 'DIPROSONE']);
      expect(r.produits.last.sansDonnees, isTrue);
      expect(r.inconnus, ['zzz']);
      expect(r.source, startsWith('© VIDAL'));
      expect(r.avertissement, isNotEmpty);
      expect(r.frequences.first.nom, 'Très fréquent');
      expect(r.appareils.map((a) => a.id), contains(null));
      final digestif = r.appareils.firstWhere((a) => a.nom == 'Système digestif');
      final nausee = digestif.effets.firstWhere((e) => e.nom == 'Nausée');
      expect(nausee.produits.map((c) => (c.id, c.frequence)), [('p2', null), ('p3', 7), ('p4', 4)]);
    });

    test('élément mal formé : toute la réponse est refusée', () {
      final abime = jsonDecode(jsonEncode(fixture['reponse'])) as Map<String, dynamic>;
      ((abime['appareils'] as List).first as Map)['effets'] = [
        {'id': 1, 'nom': 'X', 'produits': [{'id': 'p2', 'frequence': 'souvent'}]}
      ];
      expect(() => ResultatEffets.fromJson(abime),
          throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.invalidResponse)));
      expect(() => ResultatEffets.fromJson({'produits': []}), throwsA(isA<ApiException>()));
    });

    test('libellé de fréquence ; null : non précisée', () {
      expect(r.libelleFrequence(7), 'Très fréquent');
      expect(r.libelleFrequence(null), isNull);
      expect(r.libelleFrequence(1234), isNull);
    });
  });

  group('vue', () {
    test('toute l\'ordonnance, sans filtre : effets par appareil', () {
      final v = r.vue();
      expect(noms(v), containsAll(['Système digestif:2', 'Système cardiovasculaire:1', 'Non classé:1']));
      expect(v.total, 6);
    });

    test('un seul médicament', () {
      final v = r.vue(produit: 'p2');
      expect(noms(v), unorderedEquals(['Système cardiovasculaire:1', 'Système digestif:1']));
      expect(v.appareils.expand((a) => a.effets).every((e) => e.produits.every((c) => c.id == 'p2')), isTrue);
    });

    test('filtre de fréquence : un effet reste si un médicament le cite à cette fréquence', () {
      final v = r.vue(frequences: {7});
      expect(noms(v), ['Système digestif:1']);
      expect(v.appareils.single.effets.single.nom, 'Nausée');
      // les autres médicaments qui citent cet effet restent affichés, avec leur fréquence
      expect(v.appareils.single.effets.single.produits.map((c) => c.id), ['p2', 'p3', 'p4']);
    });

    test('filtre « non précisée » (null)', () {
      final v = r.vue(frequences: {FiltreFrequence.nonPrecisee});
      expect(v.appareils.expand((a) => a.effets).map((e) => e.nom),
          unorderedEquals(['Nausée', 'Diarrhée', 'Effet sans appareil']));
    });

    test('fréquences présentes, de la plus fréquente à la moins fréquente, non précisée à la fin', () {
      expect(r.vue().frequencesPresentes, [7, 2, 3, 4, FiltreFrequence.nonPrecisee]);
      expect(r.vue(produit: 'p2').frequencesPresentes, [2, FiltreFrequence.nonPrecisee]);
    });

    test('effets communs à plusieurs médicaments : du plus partagé au moins partagé', () {
      final c = r.vue().communs;
      expect(c.map((e) => (e.nom, e.produits.length)), [('Nausée', 3), ('Diarrhée', 2), ('Hémorragie', 2)]);
      expect(r.vue(produit: 'p3').communs, isEmpty);
    });

    test('tri par nombre d\'effets ou A→Z ; « Non classé » toujours en dernier', () {
      expect(r.vue().parNombre.first.nom, 'Système digestif');
      expect(r.vue().parNombre.last.nom, 'Non classé');
      expect(r.vue().parNom.map((a) => a.nom),
          ['Appareil VIDAL n° 999', 'Dermatologie', 'Système cardiovasculaire', 'Système digestif', 'Non classé']);
    });
  });
}
