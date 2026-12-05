import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/product/product_screen.dart';
import 'package:synapse/ui/shell.dart';

import '../app_harness.dart';
import 'analysis_screen_test.dart' show reponse;
import 'screen.dart';

const cetiripex = '5503c583-bf18-537e-8eda-7c9dd842b26b';
const zytrex = '3496a9e3-b9a2-51a4-b95a-8a9b785be2fe';
const mylan = '57ca888e-2c95-52aa-bf25-6feb67073cee'; // retiré, équivalents en vigueur au même dosage
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  Future<void> start(WidgetTester tester, Widget home, {double textScale = 1}) async {
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async {
            final ids = ((jsonDecode(r.body) as Map)['produits'] as List).cast<String>();
            return http.Response.bytes(utf8.encode(jsonEncode(reponse(ids))), 200);
          },
        )))!;
    phone(tester, textScale: textScale);
    await tester.pumpWidget(h.app(home));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> openAjout(WidgetTester tester, String query) async {
    await start(tester, const AnalysisScreen());
    await tap(tester, find.text('Marque, DCI ou labo'));
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  group('écran 3 : recherche d\'ajout', () {
    testWidgets('« + » ajoute, la ligne affiche « Ajouté », confirmation « Voir l\'analyse »', (tester) async {
      await openAjout(tester, 'cetiri');
      expect(find.byTooltip('Fermer'), findsOneWidget);
      expect(find.text('Terminé'), findsOneWidget);
      await tap(tester, find.byTooltip('Ajouter CETIRIPEX').first);
      expect(h.ordonnance.produits.map((p) => p.marque), ['CETIRIPEX']);
      expect(find.text('CETIRIPEX ajouté'), findsOneWidget);
      expect(find.text('Voir l\'analyse'), findsOneWidget);
      expect(find.text('Terminé · 1 médicament'), findsOneWidget);
      // Champ remis à zéro après l'ajout, prêt pour le médicament suivant
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(find.byTooltip('Ajouter ARTIZ'), findsNothing);
      // Produit non renouvelé : ajouté directement (il peut encore être délivré).
      await tester.enterText(find.byType(TextField), 'cetiri');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(find.text('Ajouté'), findsOneWidget); // CETIRIPEX, déjà dans l'analyse
      await tap(tester, find.byTooltip('Ajouter ARTIZ'));
      expect(h.ordonnance.contient('d3962245-9aa3-5078-ac35-dfb2cb2176b8'), isTrue);
      expect(find.text('Terminé · 2 médicaments'), findsOneWidget);
    });

    testWidgets('« Voir l\'analyse » revient à l\'ordonnance', (tester) async {
      await openAjout(tester, 'cetiri');
      await tap(tester, find.byTooltip('Ajouter CETIRIPEX').first);
      await tap(tester, find.text('Voir l\'analyse'));
      expect(find.text('Médicaments de l\'ordonnance'), findsOneWidget);
      expect(find.text('CETIRIPEX'), findsOneWidget);
    });

    testWidgets('« Terminé » et « Fermer » reviennent à l\'ordonnance', (tester) async {
      await openAjout(tester, 'cetiri');
      await tap(tester, find.text('Terminé'));
      expect(find.text('Aucun médicament'), findsOneWidget);
      await tap(tester, find.text('Marque, DCI ou labo'));
      await tap(tester, find.byTooltip('Fermer'));
      expect(find.text('Aucun médicament'), findsOneWidget);
    });

    testWidgets('ordonnance complète (30) : ajout refusé avec message', (tester) async {
      await start(tester, const AnalysisScreen());
      final ids = [for (final r in h.store.db.raw.select('SELECT id FROM produit WHERE id NOT IN (?) LIMIT 30', [cetiripex])) r['id'] as String];
      for (final id in ids) {
        h.ordonnance.ajouter(h.store.db.productById(id)!);
      }
      await tester.pumpAndSettle();
      await tap(tester, find.text('Ajouter un médicament'));
      await tester.enterText(find.byType(TextField), 'cetiripex');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      await tap(tester, find.byTooltip('Ajouter CETIRIPEX').first);
      expect(h.ordonnance.contient(cetiripex), isFalse);
      expect(find.textContaining('30 médicaments au plus'), findsOneWidget);
    });
  });

  group('écran 3b : produit retiré', () {
    testWidgets('feuille : motif, équivalents en vigueur, « Ajouter à la place »', (tester) async {
      await openAjout(tester, 'cetirizine mylan');
      await tap(tester, find.byTooltip('Ajouter CETIRIZINE MYLAN (retiré)'));
      expect(find.text('CETIRIZINE MYLAN est retiré'), findsOneWidget);
      expect(find.textContaining('Retiré le 31/03/2024'), findsOneWidget);
      expect(find.textContaining('MOTIF COMMERCIAL'), findsOneWidget);
      expect(find.text('Équivalents en vigueur — même dosage'), findsOneWidget);
      for (final m in ['CETIRIPEX', 'HISTARIZINE', 'ZYTREX']) {
        expect(find.byTooltip('Ajouter $m à la place'), findsOneWidget);
      }
      expect(find.byTooltip('Ajouter ARTIZ à la place'), findsNothing); // non renouvelé : pas proposé
      await tap(tester, find.byTooltip('Ajouter ZYTREX à la place'));
      expect(h.ordonnance.produits.map((p) => p.id), [zytrex]);
      expect(find.text('ZYTREX ajouté'), findsOneWidget);
    });

    testWidgets('« Ajouter quand même » et « Annuler »', (tester) async {
      await openAjout(tester, 'cetirizine mylan');
      await tap(tester, find.byTooltip('Ajouter CETIRIZINE MYLAN (retiré)'));
      await tap(tester, find.text('Annuler'));
      expect(h.ordonnance.produits, isEmpty);
      await tap(tester, find.byTooltip('Ajouter CETIRIZINE MYLAN (retiré)'));
      await tap(tester, find.text('Ajouter CETIRIZINE MYLAN quand même'));
      expect(h.ordonnance.produits.map((p) => p.id), [mylan]);
    });

    testWidgets('golden feuille produit retiré', (tester) async {
      await openAjout(tester, 'cetirizine mylan');
      await tap(tester, find.byTooltip('Ajouter CETIRIZINE MYLAN (retiré)'));
      await golden(tester, find.byType(MaterialApp), 'ajout_retire_light');
    });
  });

  group('fiche produit (C2, C3)', () {
    testWidgets('« + » ajoute, puis coche « déjà dans l\'analyse »', (tester) async {
      await start(tester, const ProductScreen(productId: doliprane));
      await tap(tester, find.byTooltip('Ajouter DOLIPRANE à l\'analyse'));
      expect(h.ordonnance.contient(doliprane), isTrue);
      expect(find.text('DOLIPRANE ajouté'), findsOneWidget);
      expect(find.byTooltip('Ajouter DOLIPRANE à l\'analyse'), findsNothing);
      expect(find.bySemanticsLabel('DOLIPRANE est déjà dans l\'analyse'), findsOneWidget);
    });

    testWidgets('produit retiré : feuille des équivalents', (tester) async {
      await start(tester, const ProductScreen(productId: mylan));
      await tap(tester, find.byTooltip('Ajouter CETIRIZINE MYLAN (retiré) à l\'analyse'));
      expect(find.text('CETIRIZINE MYLAN est retiré'), findsOneWidget);
    });

    testWidgets('golden fiche déjà ajoutée', (tester) async {
      await start(tester, const ProductScreen(productId: doliprane));
      await tap(tester, find.byTooltip('Ajouter DOLIPRANE à l\'analyse'));
      ScaffoldMessenger.of(tester.element(find.byType(ProductScreen))).removeCurrentSnackBar();
      await tester.pumpAndSettle();
      await golden(tester, find.byType(MaterialApp), 'fiche_ajoutee_light');
    });
  });

  group('dans la coque', () {
    testWidgets('fiche ouverte depuis Recherche : « Voir l\'analyse » ouvre l\'onglet Analyse', (tester) async {
      await start(tester, const AppShell(initialTab: ShellTab.search));
      await tester.enterText(find.byType(TextField), 'doliprane');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      await tap(tester, find.text('DOLIPRANE').first);
      await tap(tester, find.byTooltip('Ajouter DOLIPRANE à l\'analyse'));
      await tap(tester, find.text('Voir l\'analyse'));
      expect(find.text('Médicaments de l\'ordonnance'), findsOneWidget);
      expect(find.byType(AnalysisScreen), findsOneWidget);
    });

    testWidgets('l\'onglet Recherche simple n\'a pas de bouton « + »', (tester) async {
      await start(tester, const AppShell(initialTab: ShellTab.search));
      await tester.enterText(find.byType(TextField), 'doliprane');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expect(find.byTooltip('Ajouter DOLIPRANE'), findsNothing);
    });

    testWidgets('golden recherche d\'ajout', (tester) async {
      await start(tester, const AnalysisScreen());
      h.ordonnance.ajouter(h.store.db.productById(cetiripex)!);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Ajouter un médicament'));
      await tester.enterText(find.byType(TextField), 'cetiri');
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await golden(tester, find.byType(MaterialApp), 'ajout_recherche_light');
    });
  });
}
