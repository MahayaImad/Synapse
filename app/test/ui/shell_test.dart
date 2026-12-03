import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/ui/about/about_screen.dart';
import 'package:synapse/ui/product/product_screen.dart';
import 'package:synapse/ui/search/search_screen.dart';
import 'package:synapse/ui/shell.dart';
import 'package:synapse/ui/widgets/info_row.dart';
import 'package:synapse/ui/widgets/product_tile.dart';

import '../app_harness.dart';
import 'screen.dart';

void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(h.app(const AppShell()));
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String label) async {
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
    await tester.pumpAndSettle();
  }

  NavigationBar bar(WidgetTester tester) => tester.widget<NavigationBar>(find.byType(NavigationBar));

  testWidgets('quatre destinations libellées, la recherche au démarrage', (tester) async {
    phone(tester);
    await open(tester);
    for (final label in ['Accueil', 'Recherche', 'Analyse', 'À propos']) {
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)), findsOneWidget, reason: label);
    }
    expect(bar(tester).selectedIndex, 1);
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets("l'onglet actif est annoncé comme sélectionné", (tester) async {
    phone(tester);
    await open(tester);
    final handle = tester.ensureSemantics();
    expect(
      tester.getSemantics(find.descendant(of: find.byType(NavigationBar), matching: find.text('Recherche'))),
      containsSemantics(isSelected: true),
    );
    handle.dispose();
  });

  testWidgets('la recherche garde sa saisie et ses résultats après un aller-retour', (tester) async {
    phone(tester);
    await open(tester);
    await typeQuery(tester, 'cetirizine');
    final avant = find.byType(ProductTile).evaluate().length;
    expect(avant, greaterThan(0));
    await tab(tester, 'À propos');
    expect(find.byType(AboutScreen), findsOneWidget);
    expect(bar(tester).selectedIndex, 3);
    await tab(tester, 'Recherche');
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'cetirizine');
    expect(find.byType(ProductTile).evaluate().length, avant);
  });

  testWidgets('la fiche s\'ouvre dans l\'onglet : la barre reste visible', (tester) async {
    phone(tester);
    await open(tester);
    await typeQuery(tester, 'zytrex enfant');
    await tester.tap(find.byType(ProductTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(ProductScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(BackButton), findsOneWidget);
  });

  testWidgets('retour système : ferme la fiche sans quitter l\'onglet', (tester) async {
    phone(tester);
    await open(tester);
    await typeQuery(tester, 'zytrex enfant');
    await tester.tap(find.byType(ProductTile).first);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ProductScreen), findsNothing);
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'zytrex enfant');
  });

  testWidgets("toucher l'onglet actif revient à sa racine", (tester) async {
    phone(tester);
    await open(tester);
    await typeQuery(tester, 'zytrex enfant');
    await tester.tap(find.byType(ProductTile).first);
    await tester.pumpAndSettle();
    await tab(tester, 'Recherche');
    expect(find.byType(ProductScreen), findsNothing);
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('Accueil « bientôt » ; Analyse : ordonnance vide', (tester) async {
    phone(tester);
    await open(tester);
    await tab(tester, 'Accueil');
    expect(find.text('Bientôt disponible'), findsOneWidget);
    await tab(tester, 'Analyse');
    expect(find.text('Aucun médicament'), findsOneWidget);
  });

  testWidgets('À propos n\'est construit qu\'à la première visite', (tester) async {
    phone(tester);
    await open(tester);
    expect(find.byType(AboutScreen, skipOffstage: false), findsNothing);
    await tab(tester, 'À propos');
    expect(find.byType(AboutScreen), findsOneWidget);
  });

  testWidgets('la recherche ne propose plus de menu (À propos est un onglet)', (tester) async {
    phone(tester);
    await open(tester);
    expect(find.byType(PopupMenuButton<void>), findsNothing);
  });

  testWidgets('barre : cibles ≥ 48 dp et libellées', (tester) async {
    phone(tester);
    await open(tester);
    // Destinations mesurées directement (les guides Flutter sur tout l'écran : screens_theme_test).
    final destinations = find.byType(NavigationDestination).evaluate();
    expect(destinations, hasLength(4));
    for (final e in destinations) {
      expect(e.size!.width >= 48 && e.size!.height >= 48, isTrue, reason: '${e.size}');
    }
    // Libellé lu par le lecteur d'écran pour chaque destination.
    final handle = tester.ensureSemantics();
    for (final (i, label) in ['Accueil', 'Recherche', 'Analyse', 'À propos'].indexed) {
      expect(tester.getSemantics(find.byType(NavigationDestination).at(i)),
          containsSemantics(label: '$label\nOnglet ${i + 1} sur 4', isButton: true, hasTapAction: true), reason: label);
    }
    handle.dispose();
  });

  testWidgets('police ×2 : pas de débordement de la barre', (tester) async {
    phone(tester, textScale: 2.0);
    await open(tester);
    expect(tester.takeException(), isNull);
  });

  for (final (name, scale, b) in [('light', 1.0, Brightness.light), ('dark', 1.0, Brightness.dark), ('font130', 1.3, Brightness.light)]) {
    testWidgets('golden coque $name', (tester) async {
      phone(tester, textScale: scale, brightness: b);
      await open(tester);
      await typeQuery(tester, 'cetirizine');
      await golden(tester, find.byType(MaterialApp), 'shell_search_$name');
    });
  }

  testWidgets('golden coque fiche (sombre)', (tester) async {
    phone(tester, brightness: Brightness.dark);
    await open(tester);
    await typeQuery(tester, 'zytrex enfant');
    await tester.tap(find.byType(ProductTile).first);
    await tester.pumpAndSettle();
    await golden(tester, find.byType(MaterialApp), 'shell_product_dark');
  });

  testWidgets('golden coque bientôt', (tester) async {
    phone(tester);
    await open(tester);
    await tab(tester, 'Accueil');
    await golden(tester, find.byType(MaterialApp), 'shell_soon_light');
  });

  group('droite à gauche (arabe)', () {
    Future<void> openRtl(WidgetTester tester) async {
      await tester.pumpWidget(h.app(const Directionality(textDirection: TextDirection.rtl, child: AppShell())));
      await tester.pumpAndSettle();
    }

    testWidgets('barre inversée : Accueil à droite, À propos à gauche', (tester) async {
      phone(tester);
      await openRtl(tester);
      double x(String label) =>
          tester.getCenter(find.descendant(of: find.byType(NavigationBar), matching: find.text(label))).dx;
      expect(x('Accueil'), greaterThan(x('Recherche')));
      expect(x('Recherche'), greaterThan(x('Analyse')));
      expect(x('Analyse'), greaterThan(x('À propos')));
    });

    testWidgets('loupe en tête du champ (à droite), effacer en fin (à gauche)', (tester) async {
      phone(tester);
      await openRtl(tester);
      await typeQuery(tester, 'cetirizine');
      expect(tester.getCenter(find.byIcon(Icons.search).first).dx, greaterThan(tester.getCenter(find.byIcon(Icons.close)).dx));
    });

    testWidgets('fiche : icône avant le libellé, flèche retour orientée', (tester) async {
      phone(tester);
      await openRtl(tester);
      await typeQuery(tester, 'zytrex enfant');
      await tester.tap(find.byType(ProductTile).first);
      await tester.pumpAndSettle();
      final row = find.byType(InfoRow).first;
      final carre = tester.getCenter(find.descendant(of: row, matching: find.byType(Icon))).dx;
      final libelle = tester.getCenter(find.descendant(of: row, matching: find.text('DCI'))).dx;
      expect(carre, greaterThan(libelle));
      expect(tester.getCenter(find.byType(BackButton)).dx, greaterThan(195));
      // Codes jamais réordonnés par le bidi : affichés de gauche à droite comme saisis dans la nomenclature.
      for (final code in ['01 A 003', '077/01 A 003/19']) {
        final t = tester.widget<Text>(find.byWidgetPredicate(
            (w) => w is Text && w.data?.replaceAll('\u2060', '') == code, skipOffstage: false));
        expect(t.textDirection, TextDirection.ltr, reason: code);
      }
      await golden(tester, find.byType(MaterialApp), 'shell_product_rtl');
    });
  });

  testWidgets('golden coque police ×2', (tester) async {
    phone(tester, textScale: 2.0);
    await open(tester);
    await typeQuery(tester, 'cetirizine');
    expect(tester.takeException(), isNull);
    await golden(tester, find.byType(MaterialApp), 'shell_search_font200');
  });
}
