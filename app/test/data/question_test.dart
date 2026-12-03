import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/api_settings.dart';
import 'package:synapse/data/question.dart';

/// Réponse au format réel de POST /v1/question (backend/src/synapse_api/app.py), contenu fictif.
Map<String, Object?> questionJson() =>
    jsonDecode(File('test/fixtures/api_question.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('réponse rédigée : facultative, chaque phrase renvoie à des extraits existants', () {
    final r0 = ReponseQuestion.fromJson(questionJson());
    expect(r0.reponse, isEmpty);
    expect(r0.parClaude, isFalse);
    final r = ReponseQuestion.fromJson(questionJson()
      ..['selection'] = 'claude'
      ..['reponse'] = [
        {'texte': 'Avec ZECLAR, risque de somnolence.', 'sources': [0]},
        {'texte': 'Le hoquet est signalé.', 'sources': [1, 0]},
      ]);
    expect(r.parClaude, isTrue);
    expect(r.reponse.map((p) => p.texte), ['Avec ZECLAR, risque de somnolence.', 'Le hoquet est signalé.']);
    expect(r.reponse.map((p) => p.sources), [[0], [1, 0]]);
    for (final mauvaise in [
      [{'texte': 'x', 'sources': [2]}],          // extrait inexistant
      [{'texte': 'x', 'sources': <int>[]}],      // sans source
      [{'texte': '  ', 'sources': [0]}],
      'texte',
    ]) {
      expect(() => ReponseQuestion.fromJson(questionJson()..['reponse'] = mauvaise), throwsA(isA<ApiException>()));
    }
  });

  test('lecture : extraits exacts, niveaux, citations', () {
    final r = ReponseQuestion.fromJson(questionJson());
    expect(r.hybride, isTrue);
    expect(r.incertain, isFalse);
    expect(r.extraits, hasLength(2));
    final e = r.extraits.first;
    expect(e.texte, 'Risques et mécanismes : Risque fictif de somnolence.');
    expect(e.niveau, NiveauRisque.iii);
    expect(e.rubriqueTitre, 'Interactions médicamenteuses');
    expect(e.citation, '© VIDAL — fiche VMP 6, révision du 04/05/2022');
    expect(e.produits.map((p) => p.marque), ['ZECLAR']);
    expect(r.extraits[1].niveau, isNull);
    expect(r.extraits[1].produits.map((p) => p.marque), ['PARALIQ', 'NOFEB']);
    expect(r.sansFiche, ['p17']);
    expect(r.inconnus, ['zzz']);
    expect(r.source, '© VIDAL, livraison 999 (Novembre 2026)');
  });

  test('niveau inconnu : « incertain », jamais ignoré', () {
    final j = questionJson();
    ((j['extraits'] as List).first as Map)['niveau'] = 'IV';
    expect(ReponseQuestion.fromJson(j).extraits.first.niveau, NiveauRisque.incertain);
  });

  test('mode mots-clés', () {
    final j = questionJson()..['mode'] = 'mots-clés';
    expect(ReponseQuestion.fromJson(j).hybride, isFalse);
  });

  test('extrait sans citation : réponse refusée', () {
    final j = questionJson();
    ((j['extraits'] as List).first as Map).remove('citation');
    expect(() => ReponseQuestion.fromJson(j), throwsA(isA<ApiException>()));
    final k = questionJson();
    ((k['extraits'] as List).first as Map)['citation'] = 'source inconnue';
    expect(() => ReponseQuestion.fromJson(k), throwsA(isA<ApiException>()));
  });

  test('incertain incohérent avec des extraits : refusé', () {
    expect(() => ReponseQuestion.fromJson(questionJson()..['incertain'] = true), throwsA(isA<ApiException>()));
  });

  group('client', () {
    late ApiSettings settings;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      settings = await ApiSettings.load(MemorySecretStore());
      await settings.setAddress('https://mahaya.ddns.me/synapse');
      await settings.setKey('cle-test');
    });

    test('envoie seulement les identifiants et la question', () async {
      late http.Request vu;
      final c = ApiClient(
          client: MockClient((r) async {
            vu = r;
            return http.Response.bytes(utf8.encode(jsonEncode(questionJson())), 200);
          }),
          settings: settings);
      final r = await c.question(['p3', 'p11', 'p3'], '  ça donne sommeil ?  ');
      expect(vu.method, 'POST');
      expect(vu.url.toString(), 'https://mahaya.ddns.me/synapse/v1/question');
      expect(jsonDecode(vu.body), {'produits': ['p3', 'p11'], 'question': 'ça donne sommeil ?'});
      expect(r.extraits, hasLength(2));
    });

    test('limites vérifiées avant tout envoi', () async {
      var appels = 0;
      final c = ApiClient(client: MockClient((r) async => http.Response('', 200 + 0 * appels++)), settings: settings);
      expect(() => c.question([], 'allaitement'), throwsArgumentError);
      expect(() => c.question(['p1'], 'ab'), throwsArgumentError);
      expect(() => c.question(['p1'], 'x' * 501), throwsArgumentError);
      expect(() => c.question([for (var i = 0; i < 31; i++) 'p$i'], 'allaitement'), throwsArgumentError);
      expect(appels, 0);
    });
  });
}
