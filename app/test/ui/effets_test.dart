import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/analysis/effets_tab.dart';
import 'package:synapse/ui/search/search_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';
const amoxil = '65e82dfa-da11-58f0-9111-1a1d1a201efb';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const asthalin = '8fa667b3-d3e5-59e4-a8dc-a206670aecd8';

const source = '© VIDAL, livraison 999 (Novembre 2026)';
const avertissement = 'Outil d\'aide à la dispensation : la décision reste au pharmacien.';

/// Fréquences VIDAL (libellé, rang) ; effets FICTIFS, pour l'affichage seulement.
const frequences = [
  {'id': 7, 'nom': 'Très fréquent', 'rang': 1},
  {'id': 2, 'nom': 'Fréquent', 'rang': 2},
  {'id': 3, 'nom': 'Peu fréquent', 'rang': 3},
  {'id': 4, 'nom': 'Rare', 'rang': 4},
];

Map<String, Object?> effet(int id, String nom, Map<String, int?> produits) => {
      'id': id,
      'nom': nom,
      'produits': [for (final e in produits.entries) {'id': e.key, 'frequence': e.value}],
    };

Map<String, Object?> reponse({List<String> sansDonnees = const [], List<String> inconnus = const [], bool liaison = false}) => {
      'produits': [
        {'id': doliprane, 'marque': 'DOLIPRANE', 'liaison_a_verifier': false, 'sans_donnees': false},
        {'id': amlor, 'marque': 'AMLOR', 'liaison_a_verifier': liaison, 'sans_donnees': false},
        {'id': amoxil, 'marque': 'AMOXIL', 'liaison_a_verifier': false, 'sans_donnees': false},
        for (final id in sansDonnees) {'id': id, 'marque': 'ASTHALIN', 'liaison_a_verifier': false, 'sans_donnees': true},
      ],
      'appareils': [
        {
          'id': 404,
          'nom': 'Système digestif',
          'effets': [
            effet(1, 'Diarrhée', {amoxil: 7, amlor: 3}),
            effet(2, 'Nausée', {doliprane: 4, amlor: 2, amoxil: 2}),
            effet(3, 'Douleur abdominale', {amlor: 2}),
          ],
        },
        {
          'id': 400,
          'nom': 'Système cardiovasculaire',
          'effets': [
            effet(4, 'Œdème périphérique', {amlor: 7}),
            effet(5, 'Palpitations', {amlor: 2}),
          ],
        },
        {
          'id': 402,
          'nom': 'Dermatologie',
          'effets': [effet(6, 'Éruption cutanée', {amoxil: 2, doliprane: 4})],
        },
        {
          'id': null,
          'nom': 'Non classé',
          'effets': [effet(7, 'Malaise', {amlor: null})],
        },
      ],
      'frequences': frequences,
      'inconnus': inconnus,
      'source': source,
      'avertissement': avertissement,
    };

void main() {
  late Harness h;
  tearDown(() => h.dispose());
  var appelsEffets = 0;

  Future<void> open(WidgetTester tester, List<String> ids, Map<String, Object?> Function() serveur,
      {Brightness brightness = Brightness.light, double textScale = 1, bool rtl = false}) async {
    appelsEffets = 0;
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async {
            if (r.url.path.endsWith('/v1/effets')) {
              appelsEffets++;
              return http.Response.bytes(utf8.encode(jsonEncode(serveur())), 200);
            }
            return http.Response.bytes(utf8.encode(jsonEncode({'source': source, 'alertes': [], 'non_verifiables': [],
              'inconnus': [], 'avertissement': avertissement})), 200);
          },
        )))!;
    phone(tester, brightness: brightness, textScale: textScale);
    for (final id in ids) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    const ecran = AnalysisScreen();
    await tester.pumpWidget(h.app(rtl ? const Directionality(textDirection: TextDirection.rtl, child: ecran) : ecran));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Effets indésirables'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Effets indésirables'));
    await tester.pumpAndSettle();
    // Réponse HTTP simulée hors de l'horloge de test.
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder ligne(String appareil) => find.bySemanticsLabel(RegExp('^$appareil, '));

  testWidgets('ordonnance vide : invitation à ajouter, aucun appel', (tester) async {
    await open(tester, [], reponse);
    expect(find.text('Pas encore d\'effets indésirables à afficher'), findsOneWidget);
    expect(appelsEffets, 0);
    await tap(tester, find.widgetWithText(FilledButton, 'Ajouter un médicament'));
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('par appareil, du plus fourni au moins fourni ; « Non classé » en dernier ; source © VIDAL', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    expect(appelsEffets, 1);
    expect(find.text('Par appareil · 7 effets indésirables'), findsOneWidget);
    final y = [for (final a in ['Système digestif', 'Système cardiovasculaire', 'Dermatologie', 'Non classé'])
      tester.getTopLeft(ligne(a)).dy];
    expect(y, [...y]..sort());
    expect(ligne('Système digestif'), findsOneWidget);
    expect(find.bySemanticsLabel('Système digestif, 3 effets'), findsOneWidget);
    expect(find.textContaining(source), findsOneWidget);
    expect(find.textContaining('fréquences issues des RCP'), findsOneWidget);
  });

  testWidgets('tri A → Z', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    await tap(tester, find.text('A–Z'));
    final y = [for (final a in ['Dermatologie', 'Système cardiovasculaire', 'Système digestif', 'Non classé'])
      tester.getTopLeft(ligne(a)).dy];
    expect(y, [...y]..sort());
  });

  testWidgets('effets communs à plusieurs médicaments, du plus partagé au moins partagé', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    expect(find.text('Effets communs à plusieurs médicaments · 3'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Nausée')).dy, lessThan(tester.getTopLeft(find.text('Diarrhée')).dy));
    expect(find.text('DOLIPRANE · AMLOR · AMOXIL'), findsOneWidget);
  });

  testWidgets('filtre de fréquence', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    expect(find.widgetWithText(FilterChip, 'Non précisée'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilterChip, 'Très fréquent'));
    expect(find.text('Par appareil · 2 effets indésirables'), findsOneWidget);
    expect(ligne('Dermatologie'), findsNothing);
    await tap(tester, find.widgetWithText(FilterChip, 'Très fréquent'));
    expect(find.text('Par appareil · 7 effets indésirables'), findsOneWidget);
  });

  testWidgets('un seul médicament : ses effets, sans section « communs »', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    await tap(tester, find.text('Toute l\'ordonnance'));
    await tap(tester, find.text('AMOXIL').last);
    expect(find.text('Par appareil · 3 effets indésirables'), findsOneWidget);
    expect(find.textContaining('Effets communs'), findsNothing);
    expect(ligne('Système cardiovasculaire'), findsNothing);
  });

  testWidgets('détail d\'un appareil (D2) : effets du plus fréquent au moins fréquent, médicaments et fréquences',
      (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    await tap(tester, ligne('Système digestif'));
    expect(find.byType(EffetsAppareilScreen), findsOneWidget);
    expect(find.text('Système digestif · 3'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Diarrhée')).dy, lessThan(tester.getTopLeft(find.text('Nausée')).dy));
    expect(find.text('AMOXIL : Très fréquent'), findsOneWidget);
    expect(find.text('DOLIPRANE : Rare'), findsOneWidget);
    expect(find.textContaining(source), findsOneWidget);
  });

  testWidgets('fréquence absente : « Non précisée », jamais inventée', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], reponse);
    await tap(tester, ligne('Non classé'));
    expect(find.text('AMLOR : Non précisée'), findsOneWidget);
  });

  testWidgets('produit sans données, correspondance à vérifier, inconnu : signalés', (tester) async {
    await open(tester, [doliprane, amlor, amoxil, asthalin],
        () => reponse(sansDonnees: [asthalin], inconnus: ['zzz'], liaison: true));
    expect(find.textContaining('ASTHALIN : effets indésirables absents de VIDAL'), findsOneWidget);
    expect(find.text('AMLOR : correspondance VIDAL à vérifier.'), findsOneWidget);
    expect(find.textContaining('1 médicament inconnu du serveur'), findsOneWidget);
  });

  testWidgets('relancés quand l\'ordonnance change', (tester) async {
    await open(tester, [doliprane, amlor], reponse);
    expect(appelsEffets, 1);
    h.ordonnance.ajouter(h.store.db.productById(amoxil)!);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(appelsEffets, 2);
  });

  testWidgets('échec du serveur : message et « Réessayer »', (tester) async {
    var echec = true;
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async => echec ? http.Response('{}', 503) : http.Response.bytes(utf8.encode(jsonEncode(reponse())), 200),
        )))!;
    phone(tester);
    h.ordonnance.ajouter(h.store.db.productById(doliprane)!);
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.tap(find.text('Effets indésirables'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsOneWidget);
    echec = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Par appareil'), findsOneWidget);
  });

  group('captures', () {
    for (final b in Brightness.values) {
      testWidgets('golden synthèse ${b.name}', (tester) async {
        await open(tester, [doliprane, amlor, amoxil], reponse, brightness: b);
        await golden(tester, find.byType(AnalysisScreen), 'effets_synthese_${b.name}');
      });
    }

    testWidgets('golden droite à gauche', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], reponse, rtl: true);
      await golden(tester, find.byType(AnalysisScreen), 'effets_synthese_rtl');
    });

    testWidgets('golden police 200 %', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], reponse, textScale: 2);
      await golden(tester, find.byType(AnalysisScreen), 'effets_synthese_font200');
    });

    testWidgets('golden détail appareil', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], reponse);
      await tap(tester, ligne('Système digestif'));
      await golden(tester, find.byType(EffetsAppareilScreen), 'effets_appareil_light');
    });

    testWidgets('golden vide', (tester) async {
      await open(tester, [], reponse);
      await golden(tester, find.byType(AnalysisScreen), 'effets_vide_light');
    });
  });
}
