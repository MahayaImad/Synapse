import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/api_settings.dart';

/// Réponse réelle de GET /v1/version (format de backend/src/synapse_api/app.py).
const versionJson = {
  'nomenclature': '2026-08',
  'publie_le': '2026-09-01T10:00:00+00:00',
  'vidal': {'date': 'Novembre 2026', 'livraison': '261120101'},
};

void main() {
  late ApiSettings settings;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = await ApiSettings.load(MemorySecretStore());
    await settings.setAddress('http://192.168.100.33:8100');
    await settings.setKey('cle-test');
  });

  ApiClient client(Future<http.Response> Function(http.Request) handler, {Duration timeout = const Duration(seconds: 10)}) =>
      ApiClient(client: MockClient(handler), settings: settings, timeout: timeout);

  test('version : clé envoyée dans X-Cle-API, réponse lue', () async {
    late http.Request seen;
    final v = await client((r) async {
      seen = r;
      return http.Response(jsonEncode(versionJson), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    }).version();
    expect(seen.url.toString(), 'http://192.168.100.33:8100/v1/version');
    expect(seen.headers['X-Cle-API'], 'cle-test');
    expect(v.nomenclature, '2026-08');
    expect(v.vidalDate, 'Novembre 2026');
    expect(v.vidalLivraison, '261120101');
  });

  test('adresse avec préfixe : /synapse/v1/…', () async {
    await settings.setAddress('https://mahaya.ddns.me/synapse/');
    final urls = <String>[];
    await client((r) async {
      urls.add(r.url.toString());
      return r.url.path.endsWith('/sante') ? http.Response('{"statut":"ok"}', 200) : http.Response(jsonEncode(versionJson), 200);
    }).testConnection();
    expect(urls, ['https://mahaya.ddns.me/synapse/v1/sante', 'https://mahaya.ddns.me/synapse/v1/version']);
  });

  test('tester la connexion : santé puis version', () async {
    final urls = <String>[];
    final v = await client((r) async {
      urls.add(r.url.path);
      return r.url.path == '/v1/sante'
          ? http.Response('{"statut":"ok"}', 200)
          : http.Response(jsonEncode(versionJson), 200);
    }).testConnection();
    expect(urls, ['/v1/sante', '/v1/version']);
    expect(v.nomenclature, '2026-08');
  });

  Future<ApiFailure> failure(Future<Object?> Function() f) async {
    try {
      await f();
    } on ApiException catch (e) {
      return e.failure;
    }
    fail('ApiException attendue');
  }

  test('non configuré : aucune requête', () async {
    await settings.setKey('');
    var calls = 0;
    final c = client((r) async {
      calls++;
      return http.Response('', 200);
    });
    expect(await failure(c.version), ApiFailure.notConfigured);
    expect(calls, 0);
  });

  test('clé refusée (401)', () async {
    final c = client((r) async => http.Response('{"detail":"clé d\'accès absente ou invalide"}', 401));
    expect(await failure(c.version), ApiFailure.unauthorized);
  });

  test('serveur injoignable', () async {
    final c = client((r) async => throw const SocketException('Connection refused'));
    expect(await failure(c.version), ApiFailure.unreachable);
    final c2 = client((r) async => throw http.ClientException('Connection failed'));
    expect(await failure(c2.version), ApiFailure.unreachable);
  });

  test('délai dépassé', () async {
    final c = client((r) => Completer<http.Response>().future, timeout: const Duration(milliseconds: 20));
    expect(await failure(c.version), ApiFailure.timeout);
  });

  test('réponse invalide ou erreur serveur', () async {
    expect(await failure(client((r) async => http.Response('<html>', 200)).version), ApiFailure.invalidResponse);
    expect(await failure(client((r) async => http.Response('{"x":1}', 200)).version), ApiFailure.invalidResponse);
    expect(await failure(client((r) async => http.Response('oups', 500)).version), ApiFailure.server);
  });

  test('la clé n\'apparaît jamais dans le message d\'erreur', () async {
    final c = client((r) async => http.Response('refus cle-test', 500));
    try {
      await c.version();
    } on ApiException catch (e) {
      expect('$e', isNot(contains('cle-test')));
    }
  });

  test('effets : identifiants seulement vers /v1/effets, réponse lue ; 1 à 30 produits', () async {
    late http.Request seen;
    final c = client((r) async {
      seen = r;
      return http.Response.bytes(utf8.encode(jsonEncode(jsonDecode(File('test/fixtures/api_effets.json').readAsStringSync())['reponse'])), 200);
    });
    final r = await c.effets(['p2', 'p3', 'p2']);
    expect(seen.method, 'POST');
    expect(seen.url.path, '/v1/effets');
    expect(jsonDecode(seen.body), {'produits': ['p2', 'p3']});
    expect(r.produits, isNotEmpty);
    expect(() => c.effets([]), throwsArgumentError);
    expect(() => c.effets([for (var i = 0; i < 31; i++) 'p$i']), throwsArgumentError);
  });

  test('conseils : identifiants seulement vers /v1/conseils, réponse lue', () async {
    late http.Request seen;
    final c = client((r) async {
      seen = r;
      return http.Response.bytes(utf8.encode(jsonEncode(jsonDecode(File('test/fixtures/api_conseils.json').readAsStringSync())['reponse'])), 200);
    });
    final r = await c.conseils(['p3', 'p3', 'p11']);
    expect(seen.url.path, '/v1/conseils');
    expect(jsonDecode(seen.body), {'produits': ['p3', 'p11']});
    expect(r.produits, isNotEmpty);
    expect(() => c.conseils([]), throwsArgumentError);
  });
}
