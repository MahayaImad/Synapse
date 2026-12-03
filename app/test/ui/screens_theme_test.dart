import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/ui/about/about_screen.dart';
import 'package:synapse/ui/product/product_screen.dart';
import 'package:synapse/ui/search/search_screen.dart';
import 'package:synapse/ui/theme.dart';
import 'package:synapse/ui/widgets/info_row.dart';

import '../app_harness.dart';
import 'screen.dart';

/// Les écrans existants appliquent le thème du 2026-12-03 (maquettes `docs/maquettes/`).
void main() {
  late Harness h;
  setUp(() async => h = await Harness.create());
  tearDown(() => h.dispose());

  String idOf(String marque, String dosage) =>
      h.store.db.raw.select('select id from produit where marque = ? and dosage = ?', [marque, dosage]).first['id'] as String;

  test('aucune couleur codée en dur hors de theme.dart', () {
    final fautifs = <String>[];
    for (final f in Directory('lib/ui').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('theme.dart')) continue;
      for (final (i, line) in f.readAsLinesSync().indexed) {
        if (RegExp(r'Color\(0x|Colors\.(?!transparent\b)').hasMatch(line)) fautifs.add('${f.path}:${i + 1}');
      }
    }
    expect(fautifs, isEmpty);
  });

  group('recherche', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(h.app(const SearchScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('champ dans un bandeau aux couleurs du chrome', (tester) async {
      phone(tester);
      await open(tester);
      final theme = Theme.of(tester.element(find.byType(SearchScreen)));
      final band = tester.widget<Material>(find.byKey(const Key('search-header')));
      expect(band.color, theme.extension<ChromeColors>()!.header);
      expect(find.descendant(of: find.byKey(const Key('search-header')), matching: find.byType(TextField)), findsOneWidget);
    });

    testWidgets('champ libellé et cibles ≥ 48 dp (guides Flutter)', (tester) async {
      phone(tester);
      await open(tester);
      await typeQuery(tester, 'doliprane');
      final handle = tester.ensureSemantics();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('fiche', () {
    testWidgets('icônes d\'information blanches dans des carrés d\'accent vif', (tester) async {
      phone(tester);
      await tester.pumpWidget(h.app(ProductScreen(productId: idOf('CETIRIPEX', '10MG'))));
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(find.byType(ProductScreen)));
      final accents = theme.extension<AccentColors>()!;
      final rows = tester.widgetList<InfoRow>(find.byType(InfoRow, skipOffstage: false)).toList();
      expect(rows.length, greaterThanOrEqualTo(6));
      expect(rows.map((r) => r.accent).toSet().length, greaterThanOrEqualTo(4), reason: 'couleurs variées');
      for (final r in rows) {
        expect(accents.tous, contains(r.accent));
      }
    });

    testWidgets('titres de section en Nunito 800', (tester) async {
      phone(tester);
      await tester.pumpWidget(h.app(ProductScreen(productId: idOf('CETIRIPEX', '10MG'))));
      await tester.pumpAndSettle();
      final title = tester.widget<Text>(find.text('Informations', skipOffstage: false));
      expect(title.style!.fontWeight, FontWeight.w800);
    });
  });

  group('à propos', () {
    testWidgets('lignes d\'information avec carrés d\'accent ; champ au style du thème', (tester) async {
      phone(tester);
      await tester.pumpWidget(h.app(const AboutScreen()));
      await tester.pumpAndSettle();
      expect(find.byType(InfoRow), findsNWidgets(5));
      final field = tester.widget<TextField>(find.byKey(const Key('manifest-url')));
      expect(field.decoration!.border, isNull, reason: 'contour du thème, pas de surcharge');
      expect(field.decoration!.fillColor, isNull);
    });
  });
}
