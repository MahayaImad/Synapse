import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/analysis/fiche_vidal_screen.dart';
import 'package:synapse/ui/analysis/question_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

const lan = 'http://192.168.100.33:8100';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';

Map<String, Object?> question({bool incertain = false, String mode = 'hybride', List<String> sansFiche = const []}) {
  final j = jsonDecode(File('test/fixtures/api_question.json').readAsStringSync()) as Map<String, Object?>;
  final extraits = j['extraits'] as List;
  (extraits[0] as Map)['produits'] = [{'id': amlor, 'marque': 'AMLOR'}];
  (extraits[1] as Map)['produits'] = [{'id': doliprane, 'marque': 'DOLIPRANE'}];
  if (incertain) extraits.clear();
  return j
    ..['incertain'] = incertain
    ..['mode'] = mode
    ..['sans_fiche'] = sansFiche
    ..['inconnus'] = <String>[];
}

void main() {
  late Harness h;
  tearDown(() => h.dispose());
  late List<Map<String, Object?>> recus;

  Future<void> open(WidgetTester tester, {required http.Response Function() serveur, Brightness brightness = Brightness.light}) async {
    recus = [];
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: lan,
          apiKey: 'cle',
          apiHandler: (r) async {
            if (r.url.path.endsWith('/v1/question')) {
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
    for (final id in [doliprane, amlor]) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.pumpAndSettle();
  }

  http.Response ok(Map<String, Object?> j) => http.Response.bytes(utf8.encode(jsonEncode(j)), 200);

  Future<void> ouvrir(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Poser une question'));
    await tester.pumpAndSettle();
    expect(find.byType(QuestionScreen), findsOneWidget);
  }

  testWidgets('entrée depuis l\'ordonnance : tuile sous la liste et bouton de la barre', (tester) async {
    await open(tester, serveur: () => ok(question()));
    expect(find.text('Réponses tirées des fiches VIDAL de ces médicaments'), findsOneWidget);
    await tester.tap(find.text('Réponses tirées des fiches VIDAL de ces médicaments'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Recherche dans les fiches VIDAL de : DOLIPRANE'), findsOneWidget);
    expect(find.text('N\'écrivez ni nom ni information sur le patient.'), findsOneWidget);
    expect(find.text('Questions fréquentes'), findsOneWidget);
    await golden(tester, find.byType(MaterialApp), 'question_light');
  });

  testWidgets('question : seuls les identifiants et la question partent, extraits exacts et cités', (tester) async {
    await open(tester, serveur: () => ok(question()));
    await ouvrir(tester);
    final chercher = find.widgetWithText(FilledButton, 'Chercher dans les fiches');
    await tester.tap(chercher);
    await tester.pumpAndSettle();
    expect(find.text('Écrivez au moins 3 caractères.'), findsOneWidget);
    expect(recus, isEmpty, reason: 'question trop courte : rien n\'est envoyé');
    await tester.enterText(find.byType(TextField), 'ça donne sommeil ?');
    await tester.pump();
    await tester.tap(chercher);
    await tester.pumpAndSettle();
    expect(recus, [
      {'produits': [doliprane, amlor], 'question': 'ça donne sommeil ?'},
    ]);
    expect(find.text('2 extraits VIDAL'), findsOneWidget);
    expect(find.text('Risques et mécanismes : Risque fictif de somnolence.'), findsOneWidget);
    expect(find.text('© VIDAL — fiche VMP 6, révision du 04/05/2022'), findsOneWidget);
    expect(find.text('Niveau III'), findsOneWidget);
    expect(find.textContaining('Niveau de gravité : Association déconseillée'), findsOneWidget);
    expect(find.textContaining('mots-clés'), findsNothing);
    await tester.scrollUntilVisible(find.textContaining('la décision reste au pharmacien'), 200,
        scrollable: find.descendant(of: find.byType(QuestionScreen), matching: find.byType(Scrollable)).first);
    expect(find.text('© VIDAL, livraison 999 (Novembre 2026)'), findsOneWidget);
    await golden(tester, find.byType(MaterialApp), 'question_reponse_light');
  });

  testWidgets('réponse rédigée : renvois numérotés, clic → fiche VIDAL au passage cité', (tester) async {
    await open(tester, serveur: () => ok(question()
      ..['selection'] = 'claude'
      ..['reponse'] = [
        {'texte': 'Avec AMLOR, l\'association est déconseillée : risque de somnolence.', 'sources': [0]},
        {'texte': 'Le hoquet est signalé avec DOLIPRANE, de fréquence inconnue.', 'sources': [1]},
      ]));
    await ouvrir(tester);
    await tester.tap(find.text('Grossesse et allaitement ?'));
    await tester.pumpAndSettle();
    expect(find.text('Réponse'), findsOneWidget);
    expect(find.textContaining('l\'association est déconseillée', findRichText: true), findsOneWidget);
    expect(find.text('Références VIDAL'), findsNothing);                     // extraits non affichés : renvois seuls
    expect(find.text('Risques et mécanismes : Risque fictif de somnolence.'), findsNothing);
    expect(find.text('© VIDAL, livraison 999 (Novembre 2026)'), findsOneWidget);     // citation de la source
    expect(find.textContaining('Rédigée par l\'IA'), findsOneWidget);
    // Renvoi lu par le lecteur d'écran comme un lien vers la fiche
    Finder renvoi(String debut) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.link == true && (w.properties.label ?? '').startsWith(debut));
    expect(renvoi('Référence 1 : AMLOR, Interactions médicamenteuses'), findsOneWidget);
    expect(renvoi('Référence 2 : DOLIPRANE, Effets indésirables'), findsOneWidget);
    await golden(tester, find.byType(MaterialApp), 'question_claude_light');

    await tester.tap(renvoi('Référence 1 :'));
    await tester.pumpAndSettle();
    expect(find.text('Fiche VIDAL · AMLOR'), findsOneWidget);
    expect(find.text('Passage cité'), findsOneWidget);
    expect(find.text('Risques et mécanismes : Risque fictif de somnolence.'), findsOneWidget);
    expect(find.descendant(of: find.byType(FicheVidalScreen), matching: find.text('© VIDAL, livraison 999 (Novembre 2026)', skipOffstage: false)),
        findsOneWidget);
    await golden(tester, find.byType(MaterialApp), 'fiche_vidal_light');
  });

  testWidgets('sans réponse rédigée : la carte de l\'extrait ouvre aussi la fiche', (tester) async {
    await open(tester, serveur: () => ok(question()));
    await ouvrir(tester);
    await tester.tap(find.text('Grossesse et allaitement ?'));
    await tester.pumpAndSettle();
    expect(find.text('Réponse'), findsNothing);
    await tester.tap(find.text('Risques et mécanismes : Risque fictif de somnolence.'));
    await tester.pumpAndSettle();
    expect(find.text('Passage cité'), findsOneWidget);
  });

  testWidgets('question fréquente : recherche immédiate', (tester) async {
    await open(tester, serveur: () => ok(question()));
    await ouvrir(tester);
    await tester.tap(find.text('Grossesse et allaitement ?'));
    await tester.pumpAndSettle();
    expect(recus.single['question'], 'Grossesse et allaitement ?');
    expect(find.text('2 extraits VIDAL'), findsOneWidget);
  });

  testWidgets('rien trouvé : « Incertain » explicite', (tester) async {
    await open(tester, serveur: () => ok(question(incertain: true, mode: 'mots-clés', sansFiche: [amlor])));
    await ouvrir(tester);
    await tester.enterText(find.byType(TextField), 'xyzzy plugh');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Incertain'), findsOneWidget);
    expect(find.textContaining('Je ne trouve pas cette information'), findsOneWidget);
    expect(find.textContaining('Recherche par mots-clés seulement'), findsOneWidget);
    expect(find.text('Pas de fiche VIDAL pour : AMLOR'), findsOneWidget);
    await golden(tester, find.byType(MaterialApp), 'question_incertain_light');
  });

  testWidgets('serveur en panne : message et réessayer', (tester) async {
    var n = 0;
    await open(tester, serveur: () => n++ == 0 ? http.Response('', 503) : ok(question()));
    await ouvrir(tester);
    await tester.enterText(find.byType(TextField), 'allaitement');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Réessayer'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('2 extraits VIDAL'), findsOneWidget);
  });

  testWidgets('sombre : lisible', (tester) async {
    await open(tester, serveur: () => ok(question()), brightness: Brightness.dark);
    await ouvrir(tester);
    await tester.tap(find.text('Effets indésirables fréquents ?'));
    await tester.pumpAndSettle();
    await golden(tester, find.byType(MaterialApp), 'question_reponse_dark');
  });
}
