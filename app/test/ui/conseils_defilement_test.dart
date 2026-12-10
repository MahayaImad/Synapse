import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/shell.dart';

import '../app_harness.dart';
import 'conseils_test.dart' show amlor, amoxil, avertissement, conseil, doliprane, source;
import 'screen.dart';

const long = 'Respectez un intervalle de 4 à 6 heures entre 2 prises et ne dépassez pas la dose indiquée, '
    "en particulier chez l'enfant et le sujet âgé.";

void main() {
  for (final (echelle, coque, largeur, hauteur) in [
    (1.0, false, 390.0, 844.0), (1.3, false, 390.0, 844.0), (1.5, false, 390.0, 844.0), (1.0, true, 390.0, 844.0),
    (1.3, true, 390.0, 844.0), (2.0, true, 390.0, 844.0), (1.3, true, 340.0, 700.0), (1.6, true, 340.0, 700.0),
    (1.15, true, 320.0, 640.0),
  ]) {
    testWidgets('on atteint le dernier conseil et le pied (texte ×$echelle, ${largeur.toInt()}×${hauteur.toInt()}${coque ? ', app complète' : ''})', (tester) async {
      final h = (await tester.runAsync(() => Harness.create(
            apiAddress: 'http://192.168.100.33:8100',
            apiKey: 'cle',
            apiHandler: (r) async {
              if (r.url.path.endsWith('/v1/conseils')) {
                final produits = [
                  for (final (id, m) in [(doliprane, 'DOLIPRANE'), (amlor, 'AMLOR'), (amoxil, 'AMOXIL')])
                    {
                      'id': id,
                      'marque': m,
                      'conseils': [
                        for (final t in ['prise', 'alerte', 'alimentation', 'grossesse', 'surveillance', 'mesures'])
                          conseil(t, '$m — $t. $long', 'نص عربي $t'),
                      ],
                      'sans_conseil': false,
                    },
                ];
                return http.Response.bytes(utf8.encode(jsonEncode({'produits': produits, 'inconnus': [],
                  'a_valider': true, 'source': source, 'avertissement': avertissement})), 200);
              }
              return http.Response.bytes(utf8.encode(jsonEncode({'source': source, 'alertes': [], 'non_verifiables': [],
                'inconnus': [], 'avertissement': avertissement})), 200);
            },
          )))!;
      addTearDown(h.dispose);
      phone(tester, textScale: echelle);
      tester.view.physicalSize = Size(largeur * 2, hauteur * 2);
      if (coque) {
        // Téléphone réel : barre d'état en haut, barre de gestes Android en bas
        tester.view.padding = const FakeViewPadding(top: 24 * 2, bottom: 24 * 2);
        tester.view.viewPadding = const FakeViewPadding(top: 24 * 2, bottom: 24 * 2);
        addTearDown(tester.view.resetPadding);
        addTearDown(tester.view.resetViewPadding);
      }
      for (final id in [doliprane, amlor, amoxil]) {
        h.ordonnance.ajouter(h.store.db.productById(id)!);
      }
      await tester.pumpWidget(h.app(coque ? const AppShell(initialTab: ShellTab.analysis) : const AnalysisScreen()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Conseils'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conseils'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pumpAndSettle();
      // Défiler jusqu'au bout de la liste : la mention VIDAL (dernier élément) entièrement visible, au-dessus de la
      // barre de navigation ; le dernier conseil juste au-dessus
      final liste = find.byKey(const Key('conseils-liste'));
      await tester.fling(liste, const Offset(0, -20000), 5000);
      await tester.pumpAndSettle();
      final pied = find.textContaining(source);
      expect(pied, findsOneWidget);
      final basListe = tester.getBottomLeft(liste).dy;
      expect(tester.getBottomLeft(pied).dy, lessThanOrEqualTo(basListe), reason: 'mention VIDAL visible en entier');
      expect(tester.getBottomLeft(find.text('AMOXIL — mesures. $long')).dy, lessThan(tester.getTopLeft(pied).dy));
      expect(find.textContaining(source), findsOneWidget);
    });
  }
}
