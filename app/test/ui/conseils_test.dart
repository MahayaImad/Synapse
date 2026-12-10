import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/axone/fiche_vidal_screen.dart';
import 'package:synapse/ui/search/search_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';
const amoxil = '65e82dfa-da11-58f0-9111-1a1d1a201efb';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';

const source = '© VIDAL, livraison 999 (Novembre 2026)';
const avertissement = 'Outil d\'aide à la dispensation : la décision reste au pharmacien.';

/// Conseils FICTIFS (fiche fictive 6), pour l'affichage seulement.
Map<String, Object?> src(String rubrique, String contexte, String texte) => {
      'groupe': 6,
      'rubrique': rubrique,
      'contexte': contexte,
      'texte': texte,
      'citation': '© VIDAL — fiche VMP 6, révision du 04/05/2022',
    };

Map<String, Object?> conseil(String theme, String fr, String ar, {String statut = 'a_valider'}) => {
      'theme': theme,
      'texte_fr': fr,
      'texte_ar': ar,
      'statut': statut,
      'sources': [src('Modalitsdadministrationdutraitement', 'Modalités d\'administration du traitement', 'Administrer au cours du repas')],
    };

Map<String, Object?> reponse({bool aValider = true}) => {
      'produits': [
        {
          'id': doliprane,
          'marque': 'DOLIPRANE',
          'conseils': [
            conseil('prise', 'Prenez ce médicament au cours du repas.', 'تناول هذا الدواء أثناء الوجبة.'),
            conseil('alerte', 'Consultez si une éruption cutanée apparaît.', 'استشر الطبيب إذا ظهر طفح جلدي.'),
            conseil('conduite', 'Prudence en cas de conduite de véhicules.', 'احذر عند قيادة السيارات.'),
          ],
          'sans_conseil': false,
        },
        {
          'id': amlor,
          'marque': 'AMLOR',
          'conseils': [
            conseil('soleil', 'Évitez l\'exposition au soleil.', 'تجنب التعرض للشمس.'),
            conseil('surveillance', 'Surveillez votre tension artérielle.', 'راقب ضغط الدم.'),
          ],
          'sans_conseil': false,
        },
        {'id': amoxil, 'marque': 'AMOXIL', 'conseils': [], 'sans_conseil': true},
      ],
      'inconnus': <String>[],
      'a_valider': aValider,
      'source': source,
      'avertissement': avertissement,
    };

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  Future<void> open(WidgetTester tester, List<String> ids,
      {Brightness brightness = Brightness.light, double textScale = 1, bool rtl = false, bool aValider = true}) async {
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async {
            if (r.url.path.endsWith('/v1/conseils')) {
              return http.Response.bytes(utf8.encode(jsonEncode(reponse(aValider: aValider))), 200);
            }
            if (r.url.path.endsWith('/v1/fiches/6')) {
              return http.Response.bytes(File('test/fixtures/api_fiche.json').readAsBytesSync(), 200);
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
    await tester.ensureVisible(find.text('Conseils'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conseils'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('ordonnance vide : invitation à ajouter', (tester) async {
    await open(tester, []);
    expect(find.text('Pas encore de conseils à afficher'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Ajouter un médicament'));
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('par médicament, rangés par thème ; bandeau « à valider » ; sans conseil signalé', (tester) async {
    await open(tester, [doliprane, amlor, amoxil]);
    expect(find.textContaining('à valider'), findsOneWidget);
    expect(find.text('Prenez ce médicament au cours du repas.'), findsOneWidget);
    expect(find.text('Prise'), findsOneWidget);
    expect(find.text('Signes d\'alerte'), findsOneWidget);
    final liste = find.byKey(const Key('conseils-liste'));
    await tester.scrollUntilVisible(find.textContaining(source), 300,
        scrollable: find.descendant(of: liste, matching: find.byType(Scrollable)));
    expect(find.text('Pas de conseil VIDAL pour ce médicament.'), findsOneWidget);
    expect(find.textContaining(source), findsOneWidget);
  });

  testWidgets('conseils validés : pas de bandeau', (tester) async {
    await open(tester, [doliprane], aValider: false);
    expect(find.textContaining('à valider'), findsNothing);
  });

  testWidgets('bascule en arabe, de droite à gauche', (tester) async {
    await open(tester, [doliprane, amlor]);
    await tap(tester, find.text('العربية'));
    expect(find.text('تناول هذا الدواء أثناء الوجبة.'), findsOneWidget);
    expect(find.text('Prenez ce médicament au cours du repas.'), findsNothing);
    final d = tester.widget<Directionality>(find.ancestor(of: find.text('تناول هذا الدواء أثناء الوجبة.'),
        matching: find.byType(Directionality)).first);
    expect(d.textDirection, TextDirection.rtl);
  });

  testWidgets('le renvoi ouvre la fiche VIDAL au passage', (tester) async {
    await open(tester, [doliprane]);
    await tap(tester, find.bySemanticsLabel(RegExp('^Source 1 : Modalités')).first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.byType(FicheVidalScreen), findsOneWidget);
  });

  group('captures', () {
    for (final b in Brightness.values) {
      testWidgets('golden ${b.name}', (tester) async {
        await open(tester, [doliprane, amlor, amoxil], brightness: b);
        await golden(tester, find.byType(AnalysisScreen), 'conseils_${b.name}');
      });
    }

    testWidgets('golden arabe', (tester) async {
      await open(tester, [doliprane, amlor, amoxil]);
      await tap(tester, find.text('العربية'));
      await golden(tester, find.byType(AnalysisScreen), 'conseils_arabe');
    });

    testWidgets('golden droite à gauche', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], rtl: true);
      await golden(tester, find.byType(AnalysisScreen), 'conseils_rtl');
    });

    testWidgets('golden police 200 %', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], textScale: 2);
      await golden(tester, find.byType(AnalysisScreen), 'conseils_font200');
    });
  });
}
