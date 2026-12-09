import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/service_lecture.dart';
import 'package:synapse/ui/shell.dart';

import '../app_harness.dart';
import 'contraste.dart';
import 'lecture_screen_test.dart' show lignesFictives;
import 'screen.dart';

/// Grille d'audit de l'étape 9 : chaque écran du parcours d'analyse, en clair, sombre, police ×2 et droite à gauche.
/// Vérifie l'absence de débordement, les cibles ≥ 48 dp, les libellés et le contraste (WCAG AA).
/// Captures de relecture (non versionnées) : `AUDIT=1 flutter test test/ui/audit_test.dart --update-goldens`.
final captures = Platform.environment['AUDIT'] == '1';

const amlor = '9f33332d-836a-501c-8126-8df412a36c8b';
const amoxil = '65e82dfa-da11-58f0-9111-1a1d1a201efb';
const biprofenid = '3ad80bd3-58d6-5238-bff8-57b014cdc36a';
const doliprane = '3843c540-a154-5d1a-a449-0b8a840c3e62';
const asthalin = '8fa667b3-d3e5-59e4-a8dc-a206670aecd8';
const source = 'VIDAL Novembre 2026, livraison 999 · nomenclature 2026-08';

enum Variante { clair, sombre, police200, rtl }


void main() {
  late Harness h;
  tearDown(() => h.dispose());

  String marque(String id) => h.store.db.productById(id)!.marque;

  Map<String, Object?> alerte(String a, String b, int code, String libelle) => {
        'produit_a': {'id': a, 'marque': marque(a)},
        'produit_b': {'id': b, 'marque': marque(b)},
        'gravite': code,
        'libelle': libelle,
        'risque': 'Augmentation du risque hémorragique, par addition des effets sur l\'hémostase. Surveillance clinique '
            'étroite, notamment en début de traitement et chez le sujet âgé.',
        'conduite': 'Surveillance clinique.',
        'classes': ['Classe A', 'Classe B'],
        'liaison_a_verifier': code == 20,
        'source': source,
      };

  Map<String, Object?> reponse() => {
        'source': source,
        'alertes': [
          alerte(amlor, amoxil, 40, 'contre-indication'),
          alerte(biprofenid, amlor, 30, 'association déconseillée'),
          alerte(doliprane, amlor, 20, 'précaution d\'emploi'),
          alerte(doliprane, biprofenid, 10, 'à prendre en compte'),
          alerte(amoxil, biprofenid, 25, 'niveau à confirmer'),
        ],
        'non_verifiables': [
          {'id': asthalin, 'marque': marque(asthalin), 'couverture': 'partielle', 'manquants': ['SALBUTAMOL']},
        ],
        'inconnus': <String>[],
        'avertissement': 'Outil d\'aide à la dispensation : la décision reste au pharmacien.',
      };

  /// Réponse réelle de /v1/effets (mini-base factice), identifiants remplacés par ceux de l'ordonnance d'audit.
  Map<String, Object?> reponseEffets() {
    var texte = jsonEncode((jsonDecode(File('test/fixtures/api_effets.json').readAsStringSync()) as Map)['reponse']);
    for (final (a, b) in [('p2', doliprane), ('p3', amlor), ('p4', amoxil), ('p6', asthalin)]) {
      texte = texte.replaceAll('"$a"', '"$b"');
    }
    return jsonDecode(texte) as Map<String, Object?>;
  }

  Map<String, Object?> reponseConseils() {
    var texte = jsonEncode((jsonDecode(File('test/fixtures/api_conseils.json').readAsStringSync()) as Map)['reponse']);
    for (final (a, b) in [('p3', doliprane), ('p11', amlor), ('p2', amoxil)]) {
      texte = texte.replaceAll('"$a"', '"$b"');
    }
    return jsonDecode(texte) as Map<String, Object?>;
  }

  Map<String, Object?> reponseAxone() =>
      jsonDecode(File('test/fixtures/api_axone.json').readAsStringSync()) as Map<String, Object?>;

  Future<void> tap(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) {
      // Élément pas encore construit (liste paresseuse) : défiler jusqu'à lui.
      await tester.scrollUntilVisible(f, 200,
          scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last);
    }
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> demarrer(WidgetTester tester, Variante v, ShellTab onglet, List<String> ids,
      {bool panne = false}) async {
    h = (await tester.runAsync(() => Harness.create(
          apiAddress: 'http://192.168.100.33:8100',
          apiKey: 'cle',
          apiHandler: (r) async => panne
              ? http.Response('', 503)
              : http.Response.bytes(
                  utf8.encode(jsonEncode(r.url.path.endsWith('/v1/axone')
                      ? reponseAxone()
                      : r.url.path.endsWith('/v1/effets')
                          ? reponseEffets()
                          : r.url.path.endsWith('/v1/conseils')
                              ? reponseConseils()
                              : reponse())),
                  200),
        )))!;
    final tmp = Directory.systemTemp.createTempSync();
    addTearDown(() => tmp.deleteSync(recursive: true));
    h.lecture = ServiceLecture(
      lecteur: FauxLecteur(lignesFictives),
      choisirImage: (_) async => File('test/fixtures/ordonnance-fictive.png').copySync('${tmp.path}/photo.png').path,
      indexer: (chemin) async => IndexNomenclature.depuis(NomenclatureDb.open(chemin)),
    );
    phone(tester,
        brightness: v == Variante.sombre ? Brightness.dark : Brightness.light,
        textScale: v == Variante.police200 ? 2.0 : 1.0);
    for (final id in ids) {
      h.ordonnance.ajouter(h.store.db.productById(id)!);
    }
    await tester.pumpWidget(h.app(Directionality(
        textDirection: v == Variante.rtl ? TextDirection.rtl : TextDirection.ltr, child: AppShell(initialTab: onglet))));
    await tester.pumpAndSettle();
  }

  final ordonnance = [doliprane, amlor, amoxil, biprofenid, asthalin];

  final scenes = <String, Future<void> Function(WidgetTester, Variante)>{
    'accueil': (t, v) => demarrer(t, v, ShellTab.home, []),
    'retraits': (t, v) async {
      await demarrer(t, v, ShellTab.home, []);
      await tap(t, find.text('Retirés et non renouvelés'));
    },
    'ordonnance_vide': (t, v) => demarrer(t, v, ShellTab.analysis, []),
    'ordonnance': (t, v) => demarrer(t, v, ShellTab.analysis, ordonnance),
    'ajout': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, [doliprane]);
      await tap(t, find.text('Ajouter un médicament'));
      await t.enterText(find.byType(TextField), 'amox');
      await t.pump(const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
    },
    'interactions_vide': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, [doliprane]);
      await tap(t, find.textContaining('Interactions'));
    },
    'synthese': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.textContaining('Interactions'));
    },
    'detail': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.textContaining('Interactions'));
      await tap(t, find.textContaining('Voir le détail'));
    },
    'fiche_analyse': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.text('AMLOR'));
    },
    'effets_vide': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, []);
      await tap(t, find.text('Effets indésirables'));
    },
    'effets': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.text('Effets indésirables'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pumpAndSettle();
    },
    'conseils': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.text('Conseils'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pumpAndSettle();
    },
    'effets_appareil': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance);
      await tap(t, find.text('Effets indésirables'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pumpAndSettle();
      await tap(t, find.bySemanticsLabel(RegExp('^Système digestif, ')));
    },
    'echec': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, ordonnance, panne: true);
      await tap(t, find.textContaining('Interactions'));
    },
    'lecture_source': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, []);
      await t.tap(find.byTooltip('Lire une ordonnance imprimée'));
      await t.pumpAndSettle();
    },
    'lecture_validation': (t, v) async {
      await demarrer(t, v, ShellTab.analysis, []);
      await t.tap(find.byTooltip('Lire une ordonnance imprimée'));
      await t.pumpAndSettle();
      await t.tap(find.text('Prendre une photo'));
      await t.pump();
      for (var i = 0; i < 8; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
        await t.pump();
      }
      await t.pumpAndSettle();
    },
    'axone': (t, v) => demarrer(t, v, ShellTab.axone, ordonnance),
    'axone_reponse': (t, v) async {
      await demarrer(t, v, ShellTab.axone, ordonnance);
      // Liste de l'accueil d'Axone (pas le champ de saisie, lui aussi défilable)
      await t.scrollUntilVisible(find.text('Insuffisance rénale ?'), 200,
          scrollable: find.descendant(of: find.byType(ListView).first, matching: find.byType(Scrollable)).first);
      await tap(t, find.text('Insuffisance rénale ?'));
    },
    'a_propos': (t, v) => demarrer(t, v, ShellTab.about, []),
  };

  testWidgets('le contrôle de contraste détecte un texte trop pâle', (tester) async {
    h = await tester.runAsync(Harness.create) as Harness;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Material(
                color: const Color(0xFFFFFFFF),
                child: Column(children: [
                  const Text('pâle', style: TextStyle(color: Color(0xFFAAAAAA), fontSize: 14)),
                  FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2F80ED)),
                      onPressed: () {},
                      child: const Text('bleu vif')),
                  const Text('lisible', style: TextStyle(color: Color(0xFF17293A))),
                ])))));
    expect(contrastesInsuffisants(tester), [startsWith('« pâle »'), startsWith('« bleu vif »')]);
  });

  for (final MapEntry(key: nom, value: scene) in scenes.entries) {
    group(nom, () {
      for (final v in Variante.values) {
        testWidgets(v.name, (tester) async {
          await scene(tester, v);
          expect(tester.takeException(), isNull, reason: 'débordement ou erreur de rendu');
          if (captures) await golden(tester, find.byType(MaterialApp), 'audit/${nom}_${v.name}');
          final handle = tester.ensureSemantics();
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          // Contraste calculé depuis les styles (le contrôle de Flutter lit une capture : faux positifs sous la
          // barre de navigation, sur les coins arrondis, à cheval sur les bordures).
          expect(contrastesInsuffisants(tester), isEmpty);
          handle.dispose();
        });
      }
    });
  }
}
