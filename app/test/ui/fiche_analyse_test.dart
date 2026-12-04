import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/analysis/detail_screen.dart';
import 'package:synapse/ui/analysis/fiche_analyse.dart';
import 'package:synapse/ui/product/product_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';
const amoxil = '65e82dfa-da11-58f0-9111-1a1d1a201efb';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';

const source = 'VIDAL Novembre 2026, livraison 999 · nomenclature 2026-08';

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  String marque(String id) => h.store.db.productById(id)!.marque;

  Map<String, Object?> alerte(String a, String b, int code) => {
        'produit_a': {'id': a, 'marque': marque(a)},
        'produit_b': {'id': b, 'marque': marque(b)},
        'gravite': code,
        'libelle': 'x',
        'risque': 'Risque.',
        'conduite': '',
        'classes': ['A', 'B'],
        'liaison_a_verifier': false,
        'source': source,
      };

  Map<String, Object?> rep(List<Map<String, Object?>> alertes,
          {List<Map<String, Object?>> nonVerif = const [], List<String> inconnus = const []}) =>
      {
        'source': source,
        'alertes': alertes,
        'non_verifiables': nonVerif,
        'inconnus': inconnus,
        'avertissement': 'Outil d\'aide à la dispensation : la décision reste au pharmacien.',
      };

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Ordonnance [ids], puis fiche E de [fiche] ouverte depuis sa carte.
  Future<void> open(WidgetTester tester, List<String> ids, String fiche, Map<String, Object?> Function() serveur,
      {Brightness brightness = Brightness.light}) async {
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async => http.Response.bytes(utf8.encode(jsonEncode(serveur())), 200),
        )))!;
    phone(tester, brightness: brightness);
    for (final id in ids) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.pumpAndSettle();
    await tap(tester, find.text(marque(fiche)));
  }

  testWidgets('carte de l\'ordonnance → fiche E : identité et alertes du produit', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], amlor, () => rep([alerte(doliprane, amlor, 20), alerte(amlor, amoxil, 40)]));
    expect(find.byType(FicheAnalyse), findsOneWidget);
    expect(find.text('Dans cette ordonnance'), findsOneWidget);
    expect(find.textContaining('AMLODIPINE BESILATE', findRichText: true), findsOneWidget);
    expect(find.text('En vigueur'), findsOneWidget);
    // Du plus grave au moins grave.
    final ci = tester.getTopLeft(find.text('Contre-indication avec AMOXIL')).dy;
    final pe = tester.getTopLeft(find.text('Précaution d\'emploi avec DOLIPRANE')).dy;
    expect(ci, lessThan(pe));
  });

  testWidgets('alerte de la fiche → détail', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([alerte(doliprane, amlor, 20)]));
    await tap(tester, find.text('Précaution d\'emploi avec DOLIPRANE'));
    expect(find.byType(DetailInteractions), findsOneWidget);
  });

  testWidgets('« Fiche complète » → fiche produit', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([]));
    await tap(tester, find.byTooltip('Fiche complète'));
    expect(find.byType(ProductScreen), findsOneWidget);
  });

  testWidgets('« Retirer de l\'analyse » : retour à l\'ordonnance, « Annuler » possible', (tester) async {
    await open(tester, [doliprane, amlor, amoxil], amlor, () => rep([]));
    await tap(tester, find.text('Retirer de l\'analyse'));
    expect(find.byType(FicheAnalyse), findsNothing);
    expect(h.ordonnance.contient(amlor), isFalse);
    expect(find.text('AMLOR retiré de l\'analyse'), findsOneWidget);
    await tap(tester, find.text('Annuler'));
    expect(h.ordonnance.produits.map((p) => p.id), [doliprane, amlor, amoxil]);
  });

  testWidgets('aucune alerte, tout vérifié', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([]));
    expect(find.text('Aucune interaction avec les autres médicaments de l\'ordonnance.'), findsOneWidget);
  });

  testWidgets('aucune alerte, mais un autre médicament non vérifié : pas de conclusion', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([], inconnus: [doliprane]));
    expect(find.text('Aucune interaction avec les autres médicaments de l\'ordonnance.'), findsNothing);
    expect(find.text('Aucune interaction trouvée avec les médicaments vérifiés.'), findsOneWidget);
    expect(find.textContaining('L\'absence d\'alerte ne veut pas dire absence d\'interaction'), findsOneWidget);
  });

  testWidgets('produit lui-même non vérifiable : signalé, jamais « aucune interaction »', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([], nonVerif: [
          {'id': amlor, 'marque': 'AMLOR', 'couverture': 'aucun', 'manquants': ['AMLODIPINE']},
        ]));
    expect(find.text('Interactions non vérifiables · absent de VIDAL'), findsWidgets);
    expect(find.textContaining('Aucune interaction'), findsNothing);
  });

  testWidgets('analyse en échec : message et « Réessayer »', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => throw StateError('panne'));
    expect(find.textContaining('Réponse inattendue'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
  });

  testWidgets('effets indésirables : renvoi vers l\'onglet de l\'analyse', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([]));
    expect(find.text('Effets indésirables', skipOffstage: false), findsWidgets);
    expect(find.textContaining('onglet « Effets indésirables »', skipOffstage: false), findsOneWidget);
  });

  testWidgets('lien produit du détail → fiche E', (tester) async {
    await open(tester, [doliprane, amlor], amlor, () => rep([alerte(doliprane, amlor, 20)]));
    await tap(tester, find.text('Précaution d\'emploi avec DOLIPRANE'));
    await tap(tester, find.byTooltip('Fiche de DOLIPRANE'));
    expect(find.byType(FicheAnalyse), findsOneWidget);
    expect(find.text('Précaution d\'emploi avec AMLOR'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('golden fiche E ${b.name}', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], amlor, brightness: b,
          () => rep([alerte(amlor, amoxil, 40), alerte(doliprane, amlor, 20)]));
      await golden(tester, find.byType(FicheAnalyse), 'fiche_analyse_${b.name}');
    });
  }
}
