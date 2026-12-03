import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/about/about_screen.dart';

import '../app_harness.dart';
import '../data/api_client_test.dart' show versionJson;
import 'screen.dart';

const lan = 'http://192.168.100.33:8100';

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  Future<void> open(WidgetTester tester,
      {Future<http.Response> Function(http.Request)? api, String address = '', String key = '',
      Brightness brightness = Brightness.light}) async {
    h = (await tester.runAsync(() => Harness.create(apiHandler: api, apiAddress: address, apiKey: key)))!;
    phone(tester, brightness: brightness);
    await tester.pumpWidget(h.app(const AboutScreen()));
    await tester.pumpAndSettle();
  }

  Finder field(String k) => find.byKey(Key(k));

  Future<void> tap(WidgetTester tester, String label) async {
    final f = find.text(label);
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  testWidgets('carte serveur : adresse préremplie, clé jamais réaffichée', (tester) async {
    await open(tester, address: lan, key: 'cle-secrete');
    expect(find.text('Serveur d\'analyse', skipOffstage: false), findsOneWidget);
    final url = tester.widget<TextField>(field('api-url'));
    expect(url.controller!.text, lan);
    final key = tester.widget<TextField>(field('api-key'));
    expect(key.obscureText, isTrue);
    expect(key.controller!.text, isEmpty);
    expect(find.textContaining('Clé enregistrée', skipOffstage: false), findsWidgets);
    expect(find.textContaining('cle-secrete', skipOffstage: false), findsNothing);
  });

  testWidgets('adresse refusée : message, rien n\'est enregistré', (tester) async {
    await open(tester);
    await tester.enterText(field('api-url'), 'http://mahaya.ddns.me:8100');
    await tap(tester, 'Enregistrer le serveur');
    expect(find.textContaining('http:// seulement sur le réseau local'), findsOneWidget);
    expect(h.api.address, '');
    await tester.enterText(field('api-url'), 'serveur');
    await tap(tester, 'Enregistrer le serveur');
    expect(find.text('Adresse invalide (ex. https://mahaya.ddns.me/synapse)'), findsOneWidget);
  });

  testWidgets('enregistrer : adresse et clé gardées, champ clé vidé', (tester) async {
    await open(tester);
    await tester.enterText(field('api-url'), '$lan/');
    await tester.enterText(field('api-key'), 'nouvelle-cle');
    await tap(tester, 'Enregistrer le serveur');
    expect(h.api.address, lan);
    expect(await tester.runAsync(h.api.key), 'nouvelle-cle');
    expect(tester.widget<TextField>(field('api-key')).controller!.text, isEmpty);
    expect(find.text('Serveur enregistré'), findsOneWidget);
    expect(find.textContaining('nouvelle-cle'), findsNothing);
  });

  testWidgets('champ clé vide à l\'enregistrement : la clé existante est gardée', (tester) async {
    await open(tester, address: lan, key: 'cle-secrete');
    await tap(tester, 'Enregistrer le serveur');
    expect(await tester.runAsync(h.api.key), 'cle-secrete');
  });

  testWidgets('supprimer la clé', (tester) async {
    await open(tester, address: lan, key: 'cle-secrete');
    await tap(tester, 'Supprimer la clé');
    expect(h.api.hasKey, isFalse);
    expect(find.textContaining('Clé enregistrée'), findsNothing);
  });

  testWidgets('tester la connexion : versions du serveur affichées', (tester) async {
    await open(tester, address: lan, key: 'cle', api: (r) async {
      return r.url.path == '/v1/sante'
          ? http.Response('{"statut":"ok"}', 200)
          : http.Response(jsonEncode(versionJson), 200);
    });
    await tap(tester, 'Tester la connexion');
    expect(find.textContaining('Connexion réussie'), findsOneWidget);
    expect(find.textContaining('2026-08'), findsOneWidget);
    expect(find.textContaining('Novembre 2026'), findsOneWidget);
  });

  testWidgets('tester la connexion : clé refusée', (tester) async {
    await open(tester, address: lan, key: 'mauvaise', api: (r) async {
      return r.url.path == '/v1/sante' ? http.Response('{"statut":"ok"}', 200) : http.Response('{}', 401);
    });
    await tap(tester, 'Tester la connexion');
    expect(find.text('Clé d\'accès refusée par le serveur.'), findsOneWidget);
  });

  testWidgets('tester la connexion : non configuré, aucune requête', (tester) async {
    var calls = 0;
    await open(tester, api: (r) async {
      calls++;
      return http.Response('', 200);
    });
    await tap(tester, 'Tester la connexion');
    expect(find.text('Renseignez l\'adresse et la clé du serveur.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('tester la connexion enregistre d\'abord la saisie', (tester) async {
    await open(tester, api: (r) async {
      return r.url.path == '/v1/sante'
          ? http.Response('{"statut":"ok"}', 200)
          : http.Response(jsonEncode(versionJson), 200);
    });
    await tester.enterText(field('api-url'), lan);
    await tester.enterText(field('api-key'), 'cle');
    await tap(tester, 'Tester la connexion');
    expect(h.api.configured, isTrue);
    expect(find.textContaining('Connexion réussie'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('golden carte serveur ${b.name}', (tester) async {
      await open(tester, address: lan, key: 'cle', brightness: b, api: (r) async {
        return r.url.path == '/v1/sante'
            ? http.Response('{"statut":"ok"}', 200)
            : http.Response(jsonEncode(versionJson), 200);
      });
      await tap(tester, 'Tester la connexion');
      final card = find.ancestor(of: find.text('Serveur d\'analyse'), matching: find.byType(Card));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await golden(tester, card, 'server_card_${b.name}');
    });
  }
}
