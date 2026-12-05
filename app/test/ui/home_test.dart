import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/ui/about/about_screen.dart';
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/home/home_screen.dart';
import 'package:synapse/ui/home/retraits_screen.dart';
import 'package:synapse/ui/product/product_screen.dart';
import 'package:synapse/ui/search/search_screen.dart';
import 'package:synapse/ui/shell.dart';
import 'package:synapse/ui/widgets/product_tile.dart';

import '../app_harness.dart';
import 'screen.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<void> open(WidgetTester tester, {TextDirection direction = TextDirection.ltr}) async {
    await tester.pumpWidget(h.app(Directionality(textDirection: direction, child: const AppShell())));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  int onglet(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  testWidgets("l'app démarre sur l'Accueil", (tester) async {
    phone(tester);
    await open(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(onglet(tester), ShellTab.home.index);
    for (final t in ['Les essentiels', 'Analyser une ordonnance', 'Équivalents marque / DCI', 'Photo d\'ordonnance',
      'Retirés et non renouvelés']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
  });

  testWidgets('champ de recherche → onglet Recherche, saisie prête', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Marque, DCI ou laboratoire'));
    expect(onglet(tester), ShellTab.search.index);
    expect(find.byType(SearchScreen), findsOneWidget);
    final champ = tester.widget<EditableText>(find.byType(EditableText));
    expect(champ.focusNode.hasFocus, isTrue);
  });

  testWidgets('recherche déjà ouverte : la saisie reprend le focus', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Marque, DCI ou laboratoire'));
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(tester, find.descendant(of: find.byType(NavigationBar), matching: find.text('Accueil')));
    await tap(tester, find.text('Marque, DCI ou laboratoire'));
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
  });

  testWidgets('« Analyser une ordonnance » → onglet Analyse', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Analyser une ordonnance'));
    expect(onglet(tester), ShellTab.analysis.index);
    expect(find.byType(AnalysisScreen), findsOneWidget);
  });

  testWidgets('« Équivalents » → recherche', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Équivalents marque / DCI'));
    expect(onglet(tester), ShellTab.search.index);
  });

  testWidgets('« Photo d\'ordonnance » : propose la photo ou la galerie', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Photo d\'ordonnance'));
    expect(find.text('Lire une ordonnance imprimée'), findsOneWidget);
    expect(find.text('Choisir une image'), findsOneWidget);
  });

  testWidgets('« Retirés et non renouvelés » → liste, puis fiche', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Retirés et non renouvelés'));
    expect(find.byType(RetraitsScreen), findsOneWidget);
    expect(find.text('Retirés · 5'), findsOneWidget);
    expect(find.text('Non renouvelés · 3'), findsOneWidget);
    expect(find.byType(ProductTile), findsNWidgets(5));
    expect(find.text('CETIRIZINE MYLAN'), findsOneWidget);
    await tap(tester, find.text('Non renouvelés · 3'));
    expect(find.byType(ProductTile), findsNWidgets(3));
    expect(find.text('ARTIZ'), findsOneWidget);
    await tap(tester, find.text('ARTIZ'));
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('carte des données : version, nombre de produits → À propos', (tester) async {
    phone(tester);
    await open(tester);
    final m = h.store.meta;
    expect(find.textContaining('${m.products} produits'), findsOneWidget);
    await tap(tester, find.textContaining('${m.products} produits'));
    expect(onglet(tester), ShellTab.about.index);
    expect(find.byType(AboutScreen), findsOneWidget);
  });

  testWidgets('jamais « à jour » sans vérification réussie', (tester) async {
    phone(tester);
    await open(tester);
    expect(find.text('Données à jour'), findsNothing);
    expect(find.text('Données installées'), findsOneWidget);
  });

  testWidgets('tuiles : cibles ≥ 48 dp, boutons libellés', (tester) async {
    phone(tester);
    await open(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('police ×2 : rien ne déborde', (tester) async {
    phone(tester, textScale: 2.0);
    await open(tester);
    expect(tester.takeException(), isNull);
    await golden(tester, find.byType(MaterialApp), 'home_font200');
  });

  for (final b in Brightness.values) {
    testWidgets('golden accueil ${b.name}', (tester) async {
      phone(tester, brightness: b);
      await open(tester);
      await golden(tester, find.byType(MaterialApp), 'home_${b.name}');
    });
  }

  testWidgets('golden accueil RTL', (tester) async {
    phone(tester);
    await open(tester, direction: TextDirection.rtl);
    await golden(tester, find.byType(MaterialApp), 'home_rtl');
  });

  testWidgets('golden liste des retirés', (tester) async {
    phone(tester);
    await open(tester);
    await tap(tester, find.text('Retirés et non renouvelés'));
    await golden(tester, find.byType(MaterialApp), 'retraits_light');
  });
}
