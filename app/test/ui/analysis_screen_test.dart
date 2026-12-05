import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/data/product.dart';
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/analysis/fiche_analyse.dart';

import '../app_harness.dart';
import 'screen.dart';

const lan = 'http://192.168.100.33:8100';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const cetiripex = '5503c583-bf18-537e-8eda-7c9dd842b26b';
const zytrex = '3496a9e3-b9a2-51a4-b95a-8a9b785be2fe';

/// Réponse de /v1/analyse au format réel (voir test/fixtures/api_analyse.json).
Map<String, Object?> reponse(List<String> ids, {int? gravite, List<String> absents = const [], List<String> inconnus = const []}) => {
      'source': 'VIDAL Novembre 2026, livraison 999 · nomenclature 2026-08',
      'alertes': [
        if (gravite != null)
          {
            'produit_a': {'id': ids[0], 'marque': 'A'},
            'produit_b': {'id': ids[1], 'marque': 'B'},
            'gravite': gravite,
            'libelle': 'association déconseillée',
            'risque': 'Risque.',
            'conduite': '',
            'classes': ['X', 'Y'],
            'liaison_a_verifier': false,
            'source': 'VIDAL Novembre 2026',
          },
      ],
      'non_verifiables': [
        for (final id in absents) {'id': id, 'marque': 'M', 'couverture': 'aucun', 'manquants': ['S']},
      ],
      'inconnus': inconnus,
      'avertissement': 'Outil d\'aide à la dispensation : la décision reste au pharmacien.',
    };

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  Future<void> open(WidgetTester tester,
      {List<String> ids = const [], Map<String, Object?> Function(List<String>)? serveur, Brightness brightness = Brightness.light,
      double textScale = 1}) async {
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: lan,
          apiKey: 'cle',
          apiHandler: (r) async {
            final ids = ((jsonDecode(r.body) as Map)['produits'] as List).cast<String>();
            return http.Response.bytes(utf8.encode(jsonEncode((serveur ?? reponse)(ids))), 200);
          },
        )))!;
    phone(tester, brightness: brightness, textScale: textScale);
    for (final id in ids) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.pumpAndSettle();
  }

  Product p(String id) => h.store.db.productById(id)!;

  testWidgets('ordonnance vide (écran 1)', (tester) async {
    await open(tester);
    expect(find.text('Aucun médicament'), findsOneWidget);
    expect(find.textContaining('Ajoutez au moins deux médicaments'), findsOneWidget);
    expect(find.text('Marque, DCI ou labo'), findsOneWidget);
    expect(find.byTooltip('Vider l\'ordonnance'), findsNothing);
    await tester.tap(find.byTooltip('Lire une ordonnance imprimée'));
    await tester.pumpAndSettle();
    expect(find.text('Prendre une photo'), findsOneWidget);
  });

  testWidgets('ordonnance remplie (écran 2) : cartes, compteurs, bouton', (tester) async {
    await open(tester, ids: [doliprane, cetiripex, zytrex], serveur: (ids) => reponse(ids, gravite: 30));
    expect(find.text('Médicaments de l\'ordonnance'), findsOneWidget);
    for (final m in ['DOLIPRANE', 'CETIRIPEX', 'ZYTREX']) {
      expect(find.text(m), findsOneWidget);
    }
    expect(find.textContaining('PARACÉTAMOL'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Ordonnance.*3 médicaments')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Interactions.*1 alerte')), findsOneWidget);
    expect(find.text('Voir les interactions'), findsOneWidget);
  });

  testWidgets('un seul médicament : pas d\'analyse, invitation à en ajouter', (tester) async {
    await open(tester, ids: [doliprane]);
    expect(find.text('Voir les interactions'), findsNothing);
    expect(find.textContaining('Ajoutez un deuxième médicament'), findsOneWidget);
  });

  testWidgets('produit non vérifiable ou inconnu du serveur signalé sur sa carte', (tester) async {
    await open(tester,
        ids: [doliprane, cetiripex, zytrex], serveur: (ids) => reponse(ids, absents: [cetiripex], inconnus: [zytrex]));
    expect(find.text('Interactions non vérifiables · absent de VIDAL'), findsOneWidget);
    expect(find.text('Non vérifié · inconnu du serveur'), findsOneWidget);
  });

  testWidgets('glisser pour retirer, puis « Annuler »', (tester) async {
    await open(tester, ids: [doliprane, cetiripex, zytrex]);
    await tester.drag(find.text('CETIRIPEX'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('CETIRIPEX'), findsNothing);
    expect(h.ordonnance.contient(cetiripex), isFalse);
    expect(find.text('CETIRIPEX retiré de l\'analyse'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(h.ordonnance.produits.map((x) => x.id), [doliprane, cetiripex, zytrex]);
  });

  testWidgets('retrait accessible sans geste (action du lecteur d\'écran)', (tester) async {
    await open(tester, ids: [doliprane, cetiripex]);
    final semantics = tester.ensureSemantics();
    final node = tester.getSemantics(find.ancestor(of: find.text('DOLIPRANE'), matching: find.byType(Dismissible)));
    final action = node.getSemanticsData().customSemanticsActionIds!;
    expect(action, isNotEmpty);
    tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(node.id, SemanticsAction.customAction, action.first);
    await tester.pumpAndSettle();
    expect(h.ordonnance.contient(doliprane), isFalse);
    semantics.dispose();
  });

  testWidgets('vider l\'ordonnance après confirmation', (tester) async {
    await open(tester, ids: [doliprane, cetiripex]);
    await tester.tap(find.byTooltip('Vider l\'ordonnance'));
    await tester.pumpAndSettle();
    expect(find.text('Vider l\'ordonnance ?'), findsOneWidget);
    await tester.tap(find.text('Garder'));
    await tester.pumpAndSettle();
    expect(h.ordonnance.produits, hasLength(2));
    await tester.tap(find.byTooltip('Vider l\'ordonnance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vider'));
    await tester.pumpAndSettle();
    expect(h.ordonnance.produits, isEmpty);
    expect(find.text('Aucun médicament'), findsOneWidget);
  });

  testWidgets('vider l\'ordonnance vide aussi la conversation avec Axone', (tester) async {
    await open(tester, ids: [doliprane, cetiripex]);
    h.axone.envoyer('posologie ?', [doliprane]);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(h.axone.bulles, isNotEmpty);
    await tester.tap(find.byTooltip('Vider l\'ordonnance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vider'));
    await tester.pumpAndSettle();
    expect(h.axone.bulles, isEmpty);
  });

  testWidgets('carte → fiche depuis l\'analyse', (tester) async {
    await open(tester, ids: [doliprane, cetiripex]);
    await tester.tap(find.text('DOLIPRANE'));
    await tester.pumpAndSettle();
    expect(find.byType(FicheAnalyse), findsOneWidget);
  });

  testWidgets('« Voir les interactions » ouvre l\'onglet Interactions', (tester) async {
    await open(tester, ids: [doliprane, cetiripex]);
    await tester.tap(find.text('Voir les interactions'));
    await tester.pumpAndSettle();
    expect(tester.widget<TabBarView>(find.byType(TabBarView)).controller!.index, 1);
  });

  testWidgets('onglet Interactions : échec et « Réessayer »', (tester) async {
    var echec = true;
    await open(tester, ids: [doliprane, cetiripex], serveur: (ids) {
      if (echec) throw StateError('panne');
      return reponse(ids);
    });
    await tester.tap(find.text('Voir les interactions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Réponse inattendue'), findsOneWidget);
    echec = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsNothing);
  });

  testWidgets('ajout de produit à l\'ordonnance mis à jour à l\'écran', (tester) async {
    await open(tester, ids: [doliprane]);
    h.ordonnance.ajouter(p(cetiripex));
    await tester.pumpAndSettle();
    expect(find.text('CETIRIPEX'), findsOneWidget);
    expect(find.text('Voir les interactions'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('golden ordonnance ${b.name}', (tester) async {
      await open(tester,
          ids: [doliprane, cetiripex, zytrex], brightness: b, serveur: (ids) => reponse(ids, gravite: 30, absents: [zytrex]));
      await golden(tester, find.byType(AnalysisScreen), 'analysis_ordonnance_${b.name}');
    });
  }

  testWidgets('golden ordonnance texte 200 %', (tester) async {
    await open(tester, ids: [doliprane, cetiripex], textScale: 2, serveur: (ids) => reponse(ids, gravite: 40));
    await golden(tester, find.byType(AnalysisScreen), 'analysis_ordonnance_font200');
  });

  testWidgets('golden ordonnance droite à gauche', (tester) async {
    await open(tester, ids: [doliprane, cetiripex], serveur: (ids) => reponse(ids, gravite: 20));
    await tester.pumpWidget(h.app(const Directionality(textDirection: TextDirection.rtl, child: AnalysisScreen())));
    await tester.pumpAndSettle();
    await golden(tester, find.byType(AnalysisScreen), 'analysis_ordonnance_rtl');
  });

  testWidgets('golden ordonnance vide', (tester) async {
    await open(tester);
    await golden(tester, find.byType(AnalysisScreen), 'analysis_vide_light');
  });
}
