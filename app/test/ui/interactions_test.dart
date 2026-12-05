import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/analysis/detail_screen.dart';
import 'package:synapse/ui/analysis/fiche_analyse.dart';
import 'package:synapse/ui/search/search_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';
const amoxil = '65e82dfa-da11-58f0-9111-1a1d1a201efb';
const biprofenid = '3ad80bd3-58d6-5238-bff8-57b014cdc36a';
const cetiripex = '5503c583-bf18-537e-8eda-7c9dd842b26b';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const asthalin = '8fa667b3-d3e5-59e4-a8dc-a206670aecd8';

const source = 'VIDAL Novembre 2026, livraison 999 · nomenclature 2026-08';
const avertissement = 'Outil d\'aide à la dispensation : la décision reste au pharmacien.';
const risqueLong = 'Augmentation du risque hémorragique, par addition des effets sur l\'hémostase. Surveillance clinique '
    'étroite, notamment en début de traitement et lors des modifications de posologie, en particulier chez le sujet âgé '
    'et l\'insuffisant rénal. Mesures à adapter selon le contexte.';

void main() {
  late Harness h;
  tearDown(() => h.dispose());

  String marque(String id) => h.store.db.productById(id)!.marque;

  Map<String, Object?> alerte(String a, String b, int code,
          {String libelle = '', String risque = 'Risque.', String conduite = '', bool liaison = false}) =>
      {
        'produit_a': {'id': a, 'marque': marque(a)},
        'produit_b': {'id': b, 'marque': marque(b)},
        'gravite': code,
        'libelle': libelle.isNotEmpty
            ? libelle
            : {40: 'contre-indication', 30: 'association déconseillée', 20: 'précaution d\'emploi', 10: 'à prendre en compte'}[code] ??
                'niveau $code',
        'risque': risque,
        'conduite': conduite,
        'classes': ['Classe A', 'Classe B'],
        'liaison_a_verifier': liaison,
        'source': source,
      };

  Map<String, Object?> rep(List<Map<String, Object?>> alertes,
          {List<Map<String, Object?>> nonVerif = const [], List<String> inconnus = const []}) =>
      {'source': source, 'alertes': alertes, 'non_verifiables': nonVerif, 'inconnus': inconnus, 'avertissement': avertissement};

  /// Ouvre l'onglet Interactions avec [ids] dans l'ordonnance ; [serveur] construit la réponse.
  Future<void> open(WidgetTester tester, List<String> ids, Map<String, Object?> Function() serveur,
      {Brightness brightness = Brightness.light, bool interactions = true}) async {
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
    if (interactions) {
      await tester.tap(find.text('Interactions'));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder niveau(String code) => find.byKey(Key('niveau-$code'));

  group('écran B : moins de deux médicaments', () {
    testWidgets('invitation à ajouter, bouton d\'ajout et photo d\'ordonnance', (tester) async {
      await open(tester, [doliprane], () => rep([]));
      expect(find.text('Pas encore d\'interactions à vérifier'), findsOneWidget);
      expect(find.text('Photo d\'ordonnance imprimée'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Ajouter un médicament'));
      expect(find.byType(SearchScreen), findsOneWidget);
    });
  });

  group('écran 4 : synthèse', () {
    late List<Map<String, Object?>> alertes;
    Map<String, Object?> serveur() => rep(alertes);

    testWidgets('niveaux avec compteurs, diagramme, détail et source', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], () {
        alertes = [alerte(doliprane, amlor, 20), alerte(amlor, amoxil, 20), alerte(amlor, amoxil, 10)];
        return serveur();
      });
      expect(find.descendant(of: niveau('pe'), matching: find.text('2')), findsOneWidget);
      expect(find.descendant(of: niveau('apc'), matching: find.text('1')), findsOneWidget);
      expect(tester.widget<InkWell>(find.descendant(of: niveau('ci'), matching: find.byType(InkWell))).onTap, isNull);
      expect(find.byKey(const Key('diagramme')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('DOLIPRANE et AMLOR : précaution d\'emploi')), findsOneWidget);
      expect(find.text('Voir le détail des 3 alertes'), findsOneWidget);
      expect(find.textContaining(source), findsOneWidget);
      expect(find.textContaining('contre-indication', findRichText: true), findsNothing);
    });

    testWidgets('bandeau des contre-indications, en tête', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], () => rep([alerte(amlor, amoxil, 40), alerte(doliprane, amlor, 20)]));
      expect(find.text('1 contre-indication'), findsOneWidget);
      expect(find.text('AMLOR × AMOXIL — à traiter avant la délivrance'), findsOneWidget);
      await tap(tester, find.text('1 contre-indication'));
      expect(find.byType(DetailInteractions), findsOneWidget);
      expect(find.text('Contre-indications (1)'), findsOneWidget);
      expect(find.text('Précautions d\'emploi (1)'), findsNothing);
    });

    testWidgets('filtre : toucher un niveau n\'affiche que lui, retoucher affiche tout', (tester) async {
      await open(tester, [doliprane, amlor, amoxil],
          () => rep([alerte(doliprane, amlor, 20), alerte(amlor, amoxil, 10)]));
      await tap(tester, niveau('pe'));
      expect(find.text('Voir le détail des 1 alerte'), findsNothing);
      expect(find.text('Voir le détail de 1 alerte'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('AMLOR et AMOXIL')), findsNothing);
      await tap(tester, find.text('Voir le détail de 1 alerte'));
      expect(find.text('Précautions d\'emploi (1)'), findsOneWidget);
      expect(find.text('À prendre en compte (1)'), findsNothing);
      expect(find.text('Précaution d\'emploi · modifier'), findsOneWidget);
      await tap(tester, find.text('Précaution d\'emploi · modifier'));
      await tap(tester, niveau('pe'));
      expect(find.text('Voir le détail des 2 alertes'), findsOneWidget);
    });

    testWidgets('au-delà de 8 médicaments : liste au lieu du diagramme', (tester) async {
      final ids = [for (final r in h0RawIds()) r];
      await open(tester, ids, () => rep([alerte(ids[0], ids[1], 30), alerte(ids[2], ids[3], 10)]));
      expect(find.byKey(const Key('diagramme')), findsNothing);
      expect(find.textContaining('liste à la place du diagramme'), findsOneWidget);
      expect(find.text('${marque(ids[0])} × ${marque(ids[1])}'), findsOneWidget);
      await tap(tester, find.text('${marque(ids[0])} × ${marque(ids[1])}'));
      expect(find.byType(DetailInteractions), findsOneWidget);
    });
  });

  group('jamais de faux « aucune interaction »', () {
    testWidgets('tout vérifié, aucune alerte', (tester) async {
      await open(tester, [doliprane, amlor], () => rep([]));
      expect(find.text('Aucune interaction trouvée'), findsOneWidget);
      expect(find.textContaining(source), findsOneWidget);
    });

    testWidgets('produit non vérifiable ou inconnu : pas de conclusion générale', (tester) async {
      await open(
          tester,
          [doliprane, amlor, amoxil],
          () => rep([], nonVerif: [
                {'id': amlor, 'marque': 'AMLOR', 'couverture': 'partiel', 'manquants': ['AMLODIPINE']},
              ], inconnus: [amoxil]));
      expect(find.text('Aucune interaction trouvée'), findsNothing);
      expect(find.text('Aucune interaction trouvée entre les médicaments vérifiés'), findsOneWidget);
      expect(find.textContaining('AMLODIPINE absent de VIDAL', findRichText: true), findsOneWidget);
      expect(find.textContaining('inconnu du serveur', findRichText: true), findsWidgets);
      expect(find.textContaining('L\'absence d\'alerte ne veut pas dire absence d\'interaction', findRichText: true),
          findsOneWidget);
    });
  });

  group('écran 5 : détail', () {
    testWidgets('groupes, risque, conduite, classes, source de chaque alerte', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], () => rep([
            alerte(amlor, amoxil, 30, risque: 'Risque A.', conduite: 'Surveiller.'),
            alerte(doliprane, amlor, 10, liaison: true),
          ]));
      await tap(tester, find.text('Voir le détail des 2 alertes'));
      expect(find.text('2 alertes'), findsOneWidget);
      expect(find.text('Associations déconseillées (1)'), findsOneWidget);
      expect(find.text('À prendre en compte (1)'), findsOneWidget);
      expect(find.bySemanticsLabel('AMLOR × AMOXIL'), findsOneWidget);
      expect(find.textContaining('Risque A.', findRichText: true), findsOneWidget);
      expect(find.textContaining('Surveiller.', findRichText: true), findsOneWidget);
      expect(find.text('Classe A / Classe B'), findsNWidgets(2));
      expect(find.text(source), findsNWidgets(2));
      expect(find.text('Correspondance du produit à vérifier'), findsOneWidget);
      expect(find.textContaining(avertissement), findsOneWidget);
    });

    testWidgets('« Lire la suite » et « J\'ai pris en compte » (en mémoire)', (tester) async {
      await open(tester, [doliprane, amlor], () => rep([alerte(doliprane, amlor, 20, risque: risqueLong, conduite: risqueLong)]));
      await tap(tester, find.text('Voir le détail de 1 alerte'));
      final texte = find.textContaining('Augmentation du risque', findRichText: true);
      expect(tester.widget<RichText>(texte).maxLines, 3);
      await tap(tester, find.text('Lire la suite'));
      expect(tester.widget<RichText>(texte).maxLines, isNull);
      expect(find.text('Réduire'), findsOneWidget);
      final a = h.ordonnance.analyse;
      await tap(tester, find.text('J\'ai pris en compte'));
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(h.ordonnance.analyse, same(a));
      final alerteVue = h.ordonnance.prisEnCompte;
      expect(alerteVue, hasLength(1));
      h.ordonnance.vider();
      expect(h.ordonnance.prisEnCompte, isEmpty);
    });

    testWidgets('code de gravité inconnu : « incertain » et libellé reçu', (tester) async {
      await open(tester, [doliprane, amlor], () => rep([alerte(doliprane, amlor, 25, libelle: 'niveau nouveau')]));
      expect(find.descendant(of: niveau('incertain'), matching: find.text('1')), findsOneWidget);
      await tap(tester, find.text('Voir le détail de 1 alerte'));
      expect(find.text('Incertain (1)'), findsOneWidget);
      expect(find.textContaining('niveau nouveau'), findsOneWidget);
    });

    testWidgets('médicaments non vérifiés listés à la fin', (tester) async {
      await open(
          tester,
          [doliprane, amlor, amoxil],
          () => rep([alerte(doliprane, amlor, 20)], nonVerif: [
                {'id': amoxil, 'marque': 'AMOXIL', 'couverture': 'aucun', 'manquants': ['AMOXICILLINE']},
              ]));
      await tap(tester, find.text('Voir le détail de 1 alerte'));
      expect(find.text('Non vérifiés (1)'), findsOneWidget);
      expect(find.textContaining('AMOXIL', findRichText: true), findsWidgets);
    });

    testWidgets('produit d\'une alerte → fiche', (tester) async {
      await open(tester, [doliprane, amlor], () => rep([alerte(doliprane, amlor, 20)]));
      await tap(tester, find.text('Voir le détail de 1 alerte'));
      await tap(tester, find.byTooltip('Fiche de AMLOR'));
      expect(find.byType(FicheAnalyse), findsOneWidget);
      expect(find.textContaining('AMLODIPINE BESILATE', findRichText: true), findsOneWidget);
    });
  });

  group('captures', () {
    for (final b in Brightness.values) {
      testWidgets('golden synthèse ${b.name}', (tester) async {
        await open(tester, [doliprane, amlor, amoxil, biprofenid, cetiripex], brightness: b, () => rep([
              alerte(amlor, amoxil, 40),
              alerte(doliprane, amlor, 20),
              alerte(biprofenid, cetiripex, 20),
              alerte(biprofenid, cetiripex, 10),
            ], nonVerif: [
              {'id': doliprane, 'marque': 'DOLIPRANE', 'couverture': 'partiel', 'manquants': ['CAFEINE']},
            ]));
        await golden(tester, find.byType(AnalysisScreen), 'interactions_synthese_${b.name}');
      });
    }

    testWidgets('golden synthèse droite à gauche', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], interactions: false,
          () => rep([alerte(amlor, amoxil, 40), alerte(doliprane, amlor, 20)]));
      await tester.pumpWidget(h.app(const Directionality(textDirection: TextDirection.rtl, child: AnalysisScreen())));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Interactions'));
      await golden(tester, find.byType(AnalysisScreen), 'interactions_synthese_rtl');
    });

    testWidgets('golden détail', (tester) async {
      await open(tester, [doliprane, amlor, amoxil], () => rep([
            alerte(amlor, amoxil, 30, risque: risqueLong, conduite: 'Surveiller la tension.'),
            alerte(doliprane, amlor, 10, liaison: true),
          ]));
      await tap(tester, find.text('Voir le détail des 2 alertes'));
      await golden(tester, find.byType(DetailInteractions), 'interactions_detail_light');
    });

    testWidgets('golden liste', (tester) async {
      final ids = h0RawIds();
      await open(tester, ids, () => rep([alerte(ids[0], ids[1], 40), alerte(ids[2], ids[3], 20), alerte(ids[4], ids[5], 10)]));
      await golden(tester, find.byType(AnalysisScreen), 'interactions_liste_light');
    });

    testWidgets('golden aucune interaction', (tester) async {
      await open(tester, [doliprane, amlor, asthalin], () => rep([]));
      await golden(tester, find.byType(AnalysisScreen), 'interactions_aucune_light');
    });

    testWidgets('golden vide (B)', (tester) async {
      await open(tester, [doliprane], () => rep([]));
      await golden(tester, find.byType(AnalysisScreen), 'interactions_vide_light');
    });
  });
}

/// Dix médicaments en vigueur de la nomenclature de test (au-delà de 8 : liste).
List<String> h0RawIds() => const [
      '8d79e50a-52ce-5f82-aeeb-9f7b75990504',
      '41160209-9977-5dcf-93fd-489df693a0da',
      '9f33332d-836a-501c-8126-8df412a36c8b',
      '210cfeb1-f380-5e19-972a-facc94805d39',
      '65e82dfa-da11-58f0-9111-1a1d1a201efb',
      'a680a24a-3f63-52bd-859c-db0c157153f2',
      '8fa667b3-d3e5-59e4-a8dc-a206670aecd8',
      '3ad80bd3-58d6-5238-bff8-57b014cdc36a',
      '5503c583-bf18-537e-8eda-7c9dd842b26b',
      '3843c540-a154-5d1a-a449-0b8a840c3e62',
    ];
