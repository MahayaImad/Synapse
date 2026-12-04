import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/axone/axone_screen.dart';
import 'package:synapse/ui/axone/fiche_vidal_screen.dart';
import 'package:synapse/ui/shell.dart';

import '../app_harness.dart';
import 'screen.dart';

const lan = 'http://192.168.100.33:8100';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';

Map<String, Object?> axone() => jsonDecode(File('test/fixtures/api_axone.json').readAsStringSync()) as Map<String, Object?>;

void main() {
  late Harness h;
  tearDown(() => h.dispose());
  late List<Map<String, Object?>> recus;

  Future<void> open(WidgetTester tester,
      {required http.Response Function() serveur, List<String> ordonnance = const [], Brightness brightness = Brightness.light}) async {
    recus = [];
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: lan,
          apiKey: 'cle',
          apiHandler: (r) async {
            if (r.url.path.endsWith('/v1/axone')) {
              recus.add(jsonDecode(r.body) as Map<String, Object?>);
              return serveur();
            }
            if (r.url.path.endsWith('/v1/fiches/6')) {
              return http.Response.bytes(File('test/fixtures/api_fiche.json').readAsBytesSync(), 200);
            }
            return http.Response('', 503);
          },
        )))!;
    phone(tester, brightness: brightness);
    for (final id in ordonnance) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    await tester.pumpWidget(h.app(const AppShell(initialTab: ShellTab.axone)));
    await tester.pumpAndSettle();
  }

  http.Response ok(Map<String, Object?> j) => http.Response.bytes(utf8.encode(jsonEncode(j)), 200);

  Future<void> envoyer(WidgetTester tester, String texte) async {
    await tester.enterText(find.byType(TextField), texte);
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();
  }

  Finder renvoi(String debut) =>
      find.byWidgetPredicate((w) => w is Semantics && w.properties.link == true && (w.properties.label ?? '').startsWith(debut));

  testWidgets('accueil : onglet Axone, présentation, ordonnance prise en compte', (tester) async {
    await open(tester, serveur: () => ok(axone()), ordonnance: [doliprane, amlor]);
    expect(find.text('Bonjour, je suis Axone'), findsOneWidget);
    expect(find.text('Ordonnance en cours : DOLIPRANE, AMLOR'), findsOneWidget);
    expect(find.textContaining('Sans nom ni donnée du patient'), findsOneWidget);
    expect(find.byTooltip('Nouvelle conversation'), findsNothing);
    await golden(tester, find.byType(MaterialApp), 'axone_accueil_light');
  });

  testWidgets('conversation : question, réponse citée, relance avec historique, renvoi → fiche', (tester) async {
    await open(tester, serveur: () => ok(axone()), ordonnance: [doliprane]);
    await envoyer(tester, 'ZECLAR : grossesse et allaitement ?');
    expect(recus.single, {
      'produits': [doliprane],
      'messages': [{'role': 'pharmacien', 'texte': 'ZECLAR : grossesse et allaitement ?'}],
    });
    expect(find.text('ZECLAR : grossesse et allaitement ?'), findsOneWidget);
    expect(find.textContaining('la grossesse est déconseillée du mois 1 à 3', findRichText: true), findsOneWidget);
    expect(renvoi('Référence 3 : ZECLAR, Grossesse et allaitement'), findsWidgets); // renvoi dans le texte et référence
    expect(find.text('© VIDAL, livraison 999 (Novembre 2026)'), findsOneWidget);
    expect(find.text('Grossesse (mois 1 à 3) : Déconseillé'), findsNothing);       // extraits non affichés

    await envoyer(tester, 'et chez l\'enfant ?');
    expect((recus.last['messages'] as List).map((m) => (m as Map)['role']), ['pharmacien', 'axone', 'pharmacien']);
    await golden(tester, find.byType(MaterialApp), 'axone_conversation_light');

    await tester.ensureVisible(renvoi('Référence 3 :').last);
    await tester.pumpAndSettle();
    await tester.tap(renvoi('Référence 3 :').last);
    await tester.pumpAndSettle();
    expect(find.byType(FicheVidalScreen), findsOneWidget);
    expect(find.text('Passage cité'), findsOneWidget);
  });

  testWidgets('références cliquables sous la réponse, sans le texte des passages', (tester) async {
    await open(tester, serveur: () => ok(axone()), ordonnance: [doliprane]);
    await envoyer(tester, 'ZECLAR : grossesse et allaitement ?');
    expect(find.text('Références'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Référence 1 : ZECLAR')), findsWidgets);
    expect(find.text('Grossesse (mois 1 à 3) : Déconseillé'), findsNothing);
    expect(find.textContaining('retirée'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('reference-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reference-2')));
    await tester.pumpAndSettle();
    expect(find.text('Passage cité'), findsOneWidget);
  });

  testWidgets('phrase retirée par la vérification : signalée', (tester) async {
    await open(tester, serveur: () => ok(axone()..['retirees'] = 1));
    await envoyer(tester, 'ZECLAR et grossesse ?');
    expect(find.textContaining('1 phrase non vérifiable contre les fiches a été retirée'), findsOneWidget);
  });

  testWidgets('sans réponse rédigée : références des rubriques, jamais le texte des passages', (tester) async {
    await open(tester, serveur: () => ok(axone()
      ..['reponse'] = <Object?>[]
      ..['selection'] = 'recherche'));
    await envoyer(tester, 'ZECLAR et grossesse ?');
    expect(find.textContaining('Je n\'ai pas pu rédiger de réponse vérifiée'), findsOneWidget);
    expect(find.textContaining('Rédaction indisponible sur le serveur'), findsOneWidget);
    expect(find.text('Grossesse (mois 1 à 3) : Déconseillé'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('reference-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reference-0')));
    await tester.pumpAndSettle();
    expect(find.text('Passage cité'), findsOneWidget);
  });

  testWidgets('rien trouvé', (tester) async {
    await open(tester, serveur: () => ok(axone()
      ..['reponse'] = <Object?>[]
      ..['extraits'] = <Object?>[]
      ..['incertain'] = true));
    await envoyer(tester, 'xyzzy ?');
    expect(find.text('Je ne trouve pas cette information dans les fiches VIDAL.'), findsOneWidget);
  });

  testWidgets('panne : message, réessayer ; nouvelle conversation efface tout', (tester) async {
    var n = 0;
    await open(tester, serveur: () => n++ == 0 ? http.Response('', 503) : ok(axone()));
    await envoyer(tester, 'allaitement ?');
    expect(find.text('Réessayer'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsNothing);
    expect(recus, hasLength(2));
    await tester.tap(find.byTooltip('Nouvelle conversation'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour, je suis Axone'), findsOneWidget);
    expect(find.text('allaitement ?'), findsNothing);
  });

  testWidgets('question de départ : envoi immédiat', (tester) async {
    await open(tester, serveur: () => ok(axone()), ordonnance: [amlor]);
    await tester.tap(find.text('Insuffisance rénale ?'));
    await tester.pumpAndSettle();
    expect((recus.single['messages'] as List).single, {'role': 'pharmacien', 'texte': 'Insuffisance rénale ?'});
  });

  testWidgets('sombre : lisible', (tester) async {
    await open(tester, serveur: () => ok(axone()), brightness: Brightness.dark);
    await envoyer(tester, 'ZECLAR : grossesse et allaitement ?');
    await golden(tester, find.byType(MaterialApp), 'axone_conversation_dark');
  });

  testWidgets('depuis l\'ordonnance : la tuile ouvre l\'onglet Axone', (tester) async {
    await open(tester, serveur: () => ok(axone()), ordonnance: [doliprane]);
    await tester.tap(find.text('Analyse'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demander à Axone'));
    await tester.pumpAndSettle();
    expect(find.byType(AxoneScreen), findsOneWidget);
    expect(find.text('Bonjour, je suis Axone'), findsOneWidget);
  });
}
