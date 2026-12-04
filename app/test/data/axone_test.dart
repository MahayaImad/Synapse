import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/api_settings.dart';
import 'package:synapse/data/axone.dart';
import 'package:synapse/data/fiche_vidal.dart';

/// Réponse au format réel de POST /v1/axone (générée par l'API, faux Claude, fiche fictive).
Map<String, Object?> axoneJson() =>
    jsonDecode(File('test/fixtures/api_axone.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  test('lecture : réponse, renvois, extraits cités, médicaments', () {
    final r = ReponseAxone.fromJson(axoneJson());
    expect(r.parClaude, isTrue);
    expect(r.reponse, hasLength(2));
    expect(r.reponse.first.sources, [0, 1]);
    expect(r.extraits.first.texte, 'Grossesse (mois 1 à 3) : Déconseillé');
    expect(r.extraits.first.niveau, NiveauRisque.iii);
    expect(r.extraits.first.medicaments, ['ZECLAR']);
    expect(r.medicaments.single.nom, 'ZECLAR');
    expect(r.medicaments.single.deLOrdonnance, isFalse);
    expect(r.resume, startsWith('Avec ZECLAR, la grossesse'));
    expect(r.retirees, 0);
    expect(ReponseAxone.fromJson(axoneJson()..['retirees'] = 2).retirees, 2);
    expect(() => ReponseAxone.fromJson(axoneJson()..['retirees'] = 'deux'), throwsA(isA<ApiException>()));
  });

  test('lecture stricte : renvoi inexistant, citation absente, incertain incohérent', () {
    for (final modif in <void Function(Map<String, Object?>)>[
      (j) => j['reponse'] = [{'texte': 'x', 'sources': [9]}],
      (j) => ((j['extraits'] as List).first as Map)['citation'] = 'fiche 6',
      (j) => j['source'] = 'VIDAL',
      (j) => j['incertain'] = true,
    ]) {
      expect(() => ReponseAxone.fromJson(axoneJson().also(modif)), throwsA(isA<ApiException>()));
    }
    // Phrase de conversation sans source : permise
    final r = ReponseAxone.fromJson(axoneJson()..['reponse'] = [{'texte': 'Bonjour.', 'sources': <int>[]}]);
    expect(r.reponse.single.sources, isEmpty);
  });

  group('conversation', () {
    late List<(List<String>, List<Map<String, String>>)> envois;
    late List<Completer<ReponseAxone>> attentes;
    late ConversationAxone c;

    setUp(() {
      envois = [];
      attentes = [];
      c = ConversationAxone((ids, messages) {
        envois.add((ids, messages));
        final a = Completer<ReponseAxone>();
        attentes.add(a);
        return a.future;
      });
    });

    test('historique envoyé, réponse ajoutée, relance avec contexte', () async {
      final f = c.envoyer('  ZECLAR et grossesse ?  ', ['p3']);
      expect(c.enCours, isTrue);
      attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
      await f;
      expect(c.bulles, hasLength(2));
      final g = c.envoyer('et pendant l\'allaitement ?', ['p3']);
      expect(envois.last.$2.map((m) => m['role']), ['pharmacien', 'axone', 'pharmacien']);
      expect(envois.last.$2.first['texte'], 'ZECLAR et grossesse ?');
      expect(envois.last.$2[1]['texte'], startsWith('Avec ZECLAR'));
      expect(envois.last.$1, ['p3']);
      attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
      await g;
      expect(c.bulles, hasLength(4));
    });

    test('échec : question gardée, réessayer la renvoie, une nouvelle question la remplace', () async {
      final f = c.envoyer('allaitement ?', []);
      attentes.last.completeError(const ApiException(ApiFailure.timeout));
      await f;
      expect(c.echec, ApiFailure.timeout);
      expect(c.bulles.single, isA<BullePharmacien>());
      final g = c.reessayer([]);
      expect(envois.last.$2.single['texte'], 'allaitement ?');
      attentes.last.completeError(const ApiException(ApiFailure.unreachable));
      await g;
      final h = c.envoyer('grossesse ?', []);
      expect(envois.last.$2.single['texte'], 'grossesse ?');
      attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
      await h;
      expect(c.bulles.whereType<BullePharmacien>().single.texte, 'grossesse ?');
      expect(c.echec, isNull);
    });

    test('nouvelle conversation : tout est effacé, la réponse en retard est ignorée', () async {
      final f = c.envoyer('allaitement ?', []);
      c.nouvelle();
      attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
      await f;
      expect(c.bulles, isEmpty);
      expect(c.enCours, isFalse);
    });

    test('au plus 20 tours envoyés, question trop courte ignorée', () async {
      for (var i = 0; i < 12; i++) {
        final f = c.envoyer('question $i ?', []);
        attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
        await f;
      }
      unawaited(c.envoyer('dernière ?', []));
      expect(envois.last.$2, hasLength(20));
      expect(envois.last.$2.last['texte'], 'dernière ?');
      final n = envois.length;
      attentes.last.complete(ReponseAxone.fromJson(axoneJson()));
      await c.envoyer('x', []);
      expect(envois, hasLength(n));
    });
  });

  test('client : seuls les identifiants et la conversation partent', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = await ApiSettings.load(MemorySecretStore());
    await settings.setAddress('https://mahaya.ddns.me/synapse');
    await settings.setKey('cle');
    late http.Request vu;
    final c = ApiClient(
        client: MockClient((r) async {
          vu = r;
          return http.Response.bytes(utf8.encode(jsonEncode(axoneJson())), 200);
        }),
        settings: settings);
    await c.axone(['p3', 'p3'], [{'role': 'pharmacien', 'texte': 'allaitement ?'}]);
    expect(vu.url.toString(), 'https://mahaya.ddns.me/synapse/v1/axone');
    expect(jsonDecode(vu.body), {
      'produits': ['p3'],
      'messages': [{'role': 'pharmacien', 'texte': 'allaitement ?'}],
    });
    expect(() => c.axone([], []), throwsArgumentError);
    expect(() => c.axone([], [{'role': 'axone', 'texte': 'x'}]), throwsArgumentError);
  });
}

extension on Map<String, Object?> {
  Map<String, Object?> also(void Function(Map<String, Object?>) f) {
    f(this);
    return this;
  }
}
