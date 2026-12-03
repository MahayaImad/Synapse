import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/analyse.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/api_settings.dart';

/// Réponse réelle de POST /v1/analyse (backend/tests/test_api_contrat_app.py, mini-base VIDAL factice).
final fixture = jsonDecode(File('test/fixtures/api_analyse.json').readAsStringSync()) as Map<String, dynamic>;
Map<String, dynamic> reponse() => jsonDecode(jsonEncode(fixture['reponse'])) as Map<String, dynamic>;

void main() {
  group('lecture de la réponse', () {
    test('réponse réelle de l\'API', () {
      final r = ResultatAnalyse.fromJson(reponse());
      expect(r.source, 'VIDAL Novembre 2026, livraison 999 · nomenclature 2026-08');
      expect(r.alertes, hasLength(1));
      final a = r.alertes.single;
      expect((a.produitA.id, a.produitA.marque), ('p2', 'COUMADINE'));
      expect((a.produitB.id, a.produitB.marque), ('p3', 'ZECLAR'));
      expect(a.code, 30);
      expect(a.gravite, Gravite.ad);
      expect(a.libelle, 'association déconseillée');
      expect(a.risque, startsWith('Augmentation de l\'effet'));
      expect(a.conduite, '');
      expect(a.classes, ['Antivitamines K', 'Macrolides (sauf spiramycine)']);
      expect(a.liaisonAVerifier, isFalse);
      expect(a.source, contains('VIDAL Novembre 2026'));
      final n = r.nonVerifiables.single;
      expect((n.id, n.marque, n.couverture), ('p8', 'NIMESIL', Couverture.aucune));
      expect(n.manquants, ['NIMESULIDE']);
      expect(r.inconnus, ['zzz']);
      expect(r.avertissement, contains('la décision reste au pharmacien'));
    });

    test('codes de gravité VIDAL ; code inconnu = incertain (null)', () {
      expect({for (final c in [40, 30, 20, 10, 99]) c: graviteDe(c)},
          {40: Gravite.ci, 30: Gravite.ad, 20: Gravite.pe, 10: Gravite.apc, 99: null});
    });

    test('couvertures : aucune, partielle, liaison à vérifier, autre (texte gardé)', () {
      expect(Couverture.depuis('aucun'), Couverture.aucune);
      expect(Couverture.depuis('partiel'), Couverture.partielle);
      expect(Couverture.depuis('liaison à vérifier, aucune classe'), Couverture.liaisonAVerifier);
      expect(Couverture.depuis('nouveau cas'), Couverture.autre);
      final j = reponse();
      (j['non_verifiables'] as List).first['couverture'] = 'nouveau cas';
      expect(ResultatAnalyse.fromJson(j).nonVerifiables.single.couvertureTexte, 'nouveau cas');
    });

    test('une alerte mal formée rend toute la réponse invalide (jamais d\'alerte ignorée)', () {
      for (final casse in <void Function(Map<String, dynamic>)>[
        (a) => a.remove('gravite'),
        (a) => a['gravite'] = '30',
        (a) => a.remove('produit_b'),
        (a) => a['classes'] = 'Antivitamines K',
        (a) => a.remove('source'),
      ]) {
        final j = reponse();
        casse((j['alertes'] as List).first as Map<String, dynamic>);
        expect(() => ResultatAnalyse.fromJson(j),
            throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.invalidResponse)));
      }
      final j = reponse()..remove('non_verifiables');
      expect(() => ResultatAnalyse.fromJson(j), throwsA(isA<ApiException>()));
    });
  });

  group('jamais de faux « aucune interaction »', () {
    Map<String, dynamic> vide({List<Object> nonVerif = const [], List<String> inconnus = const []}) =>
        reponse()
          ..['alertes'] = <Object>[]
          ..['non_verifiables'] = nonVerif
          ..['inconnus'] = inconnus;

    test('aucune alerte et tout vérifié : aucune interaction', () {
      final r = ResultatAnalyse.fromJson(vide());
      expect(r.complet, isTrue);
      expect(r.aucuneInteraction, isTrue);
    });

    test('aucune alerte mais produit non vérifiable ou inconnu : pas de conclusion', () {
      final nv = (reponse()['non_verifiables'] as List).first as Object;
      for (final r in [ResultatAnalyse.fromJson(vide(nonVerif: [nv])), ResultatAnalyse.fromJson(vide(inconnus: ['x']))]) {
        expect(r.complet, isFalse);
        expect(r.aucuneInteraction, isFalse);
      }
    });

    test('alerte avec liaison à vérifier : l\'analyse n\'est pas complète', () {
      final j = reponse()
        ..['non_verifiables'] = <Object>[]
        ..['inconnus'] = <String>[];
      ((j['alertes'] as List).first as Map)['liaison_a_verifier'] = true;
      final r = ResultatAnalyse.fromJson(j);
      expect(r.alertes.single.liaisonAVerifier, isTrue);
      expect(r.aucuneInteraction, isFalse);
    });
  });

  group('appel POST /v1/analyse', () {
    late ApiSettings settings;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      settings = await ApiSettings.load(MemorySecretStore());
      await settings.setAddress('http://192.168.100.33:8100');
      await settings.setKey('cle-test');
    });

    test('n\'envoie que les identifiants de produits, avec la clé', () async {
      late http.Request seen;
      final c = ApiClient(
          client: MockClient((r) async {
            seen = r;
            return http.Response.bytes(utf8.encode(jsonEncode(fixture['reponse'])), 200,
                headers: {'content-type': 'application/json'});
          }),
          settings: settings);
      final r = await c.analyser(['p2', 'p3', 'p8', 'zzz']);
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'http://192.168.100.33:8100/v1/analyse');
      expect(seen.headers['X-Cle-API'], 'cle-test');
      expect(jsonDecode(seen.body), fixture['demande']);
      expect(r.alertes.single.libelle, 'association déconseillée');
    });

    test('doublons retirés ; 2 à 30 produits, sinon aucune requête', () async {
      final bodies = <Object?>[];
      final c = ApiClient(
          client: MockClient((r) async {
            bodies.add(jsonDecode(r.body));
            return http.Response.bytes(utf8.encode(jsonEncode(fixture['reponse'])), 200);
          }),
          settings: settings);
      await c.analyser(['p2', 'p3', 'p2']);
      expect(bodies.single, {'produits': ['p2', 'p3']});
      expect(() => c.analyser(['p2', 'p2']), throwsArgumentError);
      expect(() => c.analyser([for (var i = 0; i < 31; i++) 'p$i']), throwsArgumentError);
      expect(bodies, hasLength(1));
    });

    test('réponse mal formée : invalidResponse', () async {
      final c = ApiClient(client: MockClient((r) async => http.Response('{"alertes": 3}', 200)), settings: settings);
      await expectLater(c.analyser(['p2', 'p3']),
          throwsA(isA<ApiException>().having((e) => e.failure, 'failure', ApiFailure.invalidResponse)));
    });
  });
}
