import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/settings.dart';
import 'package:synapse/ui/format.dart';
import 'package:synapse/ui/theme.dart';

double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05);
}

void main() {
  for (final b in Brightness.values) {
    test('contrastes du schéma de repli ($b)', () {
      final theme = buildTheme(fallbackScheme(b));
      final s = theme.colorScheme, w = theme.extension<StatusColors>()!;
      expect(contrast(s.onSurface, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.onSurfaceVariant, s.surface), greaterThanOrEqualTo(4.5));
      expect(contrast(s.onErrorContainer, s.errorContainer), greaterThanOrEqualTo(4.5));
      expect(contrast(w.onWarningContainer, w.warningContainer), greaterThanOrEqualTo(4.5));
      expect(theme.useMaterial3, isTrue);
    });
  }

  test('conteneurs de statut de même ton (clairs en thème clair)', () {
    final theme = buildTheme(fallbackScheme(Brightness.light));
    final w = theme.extension<StatusColors>()!;
    expect(w.warningContainer.computeLuminance(), greaterThan(0.5));
    expect((w.warningContainer.computeLuminance() - theme.colorScheme.errorContainer.computeLuminance()).abs(), lessThan(0.25));
  });

  test('pas de coupure après « / »', () => expect(noBreakAfterSlash('B/10'), 'B/\u206010'));

  group('palette du 2026-12-03', () {
    final clair = buildTheme(fallbackScheme(Brightness.light));
    final sombre = buildTheme(fallbackScheme(Brightness.dark));

    test('clair : valeurs exactes de la palette', () {
      final s = clair.colorScheme;
      expect(s.primary, SynapsePalette.acier);
      expect(SynapsePalette.acier, const Color(0xFF355872));
      expect(s.onPrimary, const Color(0xFFFFFFFF));
      expect(s.surface, const Color(0xFFF7F8F0));
      expect(s.surfaceContainerLowest, const Color(0xFFFFFFFF));
      expect(s.onSurface, const Color(0xFF17293A));
      expect(s.onSurfaceVariant, const Color(0xFF4A5A68));
      expect(s.outlineVariant, const Color(0xFFDCE6EC));
      expect(s.secondaryContainer, const Color(0xFF9CD5FF));
      expect(s.onSecondaryContainer, const Color(0xFF17293A));
      final f = clair.extension<FieldColors>()!;
      expect(f.fill, const Color(0xFFFFFFFF));
      expect(f.border, const Color(0xFF6494BA));
      final c = clair.extension<ChromeColors>()!;
      expect(c.header, const Color(0xFF355872));
      expect(c.navIndicator, const Color(0xFF9CD5FF));
    });

    for (final (nom, t) in [('clair', clair), ('sombre', sombre)]) {
      test('$nom : textes lisibles (≥ 4,5:1)', () {
        final s = t.colorScheme, c = t.extension<ChromeColors>()!, f = t.extension<FieldColors>()!;
        for (final (texte, fond, quoi) in [
          (s.onSurface, s.surface, 'texte / fond'),
          (s.onSurfaceVariant, s.surface, 'texte secondaire / fond'),
          (s.onSurface, s.surfaceContainerLowest, 'texte / carte'),
          (s.onSurfaceVariant, s.surfaceContainerLowest, 'texte secondaire / carte'),
          (s.onSurfaceVariant, f.fill, 'indication / champ'),
          (s.onPrimary, s.primary, 'bouton principal'),
          (s.onSecondaryContainer, s.secondaryContainer, 'bouton « + » / pastille'),
          (c.onHeader, c.header, 'bandeau'),
          (c.onNavIndicator, c.navIndicator, 'onglet actif de la barre'),
          (s.onErrorContainer, s.errorContainer, 'erreur'),
        ]) {
          expect(contrast(texte, fond), greaterThanOrEqualTo(4.5), reason: quoi);
        }
        expect(contrast(s.primary, s.surface), greaterThanOrEqualTo(3.0), reason: 'liens et icônes');
        expect(contrast(f.border, f.fill), greaterThanOrEqualTo(3.0), reason: 'contour de champ / champ');
        expect(contrast(f.border, s.surface), greaterThanOrEqualTo(3.0), reason: 'contour de champ / fond');
        expect(contrast(c.headerFieldBorder, c.header), greaterThanOrEqualTo(3.0), reason: 'champ sur le bandeau');
        expect(contrast(c.headerFocus, c.header), greaterThanOrEqualTo(3.0), reason: 'focus sur le bandeau');
      });

      test('$nom : gravités lisibles, sigle blanc sur pastille', () {
        final g = t.extension<SeverityColors>()!;
        for (final niveau in Gravite.values) {
          final ton = g.of(niveau);
          expect(contrast(ton.texte, ton.fond), greaterThanOrEqualTo(4.5), reason: '$niveau texte');
          expect(contrast(ton.surPastille, ton.pastille), greaterThanOrEqualTo(4.5), reason: '$niveau sigle');
        }
      });

      test('$nom : accents vifs, icône blanche lisible (≥ 3:1)', () {
        final a = t.extension<AccentColors>()!;
        expect(a.tous, hasLength(5));
        for (final c in a.tous) {
          expect(contrast(a.surAccent, c), greaterThanOrEqualTo(3.0), reason: '$c');
        }
      });
    }

    test('gravité en clair : valeurs de PRODUCT.md', () {
      final g = clair.extension<SeverityColors>()!;
      expect(g.of(Gravite.ci).pastille, const Color(0xFFB42318));
      expect(g.of(Gravite.ad).pastille, const Color(0xFFA8320A));
      expect(g.of(Gravite.pe).pastille, const Color(0xFF8A5A00));
      expect(g.of(Gravite.apc).pastille, const Color(0xFF5F6368));
      expect(g.of(Gravite.apc).fond, const Color(0xFFECEDEE));
    });

    test('accents jamais confondus avec le risque (ni rouge, ni orange, ni ambre)', () {
      double hue(Color c) => HSLColor.fromColor(c).hue;
      for (final c in clair.extension<AccentColors>()!.tous) {
        expect(hue(c), isNot(anyOf(lessThan(70), greaterThan(330))), reason: '$c');
      }
    });

    test('« non renouvelé » reprend le ton de la précaution d\'emploi (pas de 5ᵉ ambre)', () {
      final w = clair.extension<StatusColors>()!, pe = clair.extension<SeverityColors>()!.of(Gravite.pe);
      expect(w.warningContainer, pe.fond);
      expect(w.onWarningContainer, pe.texte);
    });

    test('sombre : gris ardoise, cartes plus claires que le fond', () {
      final s = sombre.colorScheme;
      expect(s.surface.computeLuminance(), lessThan(0.03));
      expect(s.surfaceContainerLowest.computeLuminance(), greaterThan(s.surface.computeLuminance()));
    });

    test('cartes blanches à ombre douce, sans bordure', () {
      expect(clair.cardTheme.color, clair.colorScheme.surfaceContainerLowest);
      expect(clair.cardTheme.elevation, greaterThan(0));
      expect((clair.cardTheme.shape! as RoundedRectangleBorder).side, BorderSide.none);
      expect(clair.dividerTheme.color, const Color(0xFFDCE6EC));
    });

    group('composants', () {
      for (final (nom, t) in [('clair', clair), ('sombre', sombre)]) {
        final s = t.colorScheme, c = t.extension<ChromeColors>()!, f = t.extension<FieldColors>()!;
        test('$nom : bandeau aux couleurs du chrome, titre Nunito 800', () {
          expect(t.appBarTheme.backgroundColor, c.header);
          expect(t.appBarTheme.foregroundColor, c.onHeader);
          expect(t.appBarTheme.centerTitle, isTrue);
          expect(t.appBarTheme.titleTextStyle!.color, c.onHeader);
          expect(t.appBarTheme.titleTextStyle!.fontWeight, FontWeight.w800);
        });

        test('$nom : barre du bas, onglet actif lisible', () {
          final n = t.navigationBarTheme;
          expect(n.backgroundColor, c.header);
          expect(n.indicatorColor, c.navIndicator);
          expect(n.labelBehavior, NavigationDestinationLabelBehavior.alwaysShow);
          expect(n.height, greaterThanOrEqualTo(64));
          expect(n.iconTheme!.resolve({WidgetState.selected})!.color, c.onNavIndicator);
          expect(n.iconTheme!.resolve({})!.color, c.onHeader);
          expect(n.labelTextStyle!.resolve({})!.color, c.onHeader);
        });

        test('$nom : champs à contour, épaissi au focus', () {
          final d = t.inputDecorationTheme;
          expect(d.fillColor, f.fill);
          expect((d.enabledBorder! as OutlineInputBorder).borderSide.color, f.border);
          final focus = d.focusedBorder! as OutlineInputBorder;
          expect(focus.borderSide.color, s.primary);
          expect(focus.borderSide.width, greaterThan(1));
          final sb = t.searchBarTheme;
          expect(sb.side!.resolve({})!.color, f.border);
          expect(sb.side!.resolve({WidgetState.focused})!.color, s.primary);
          expect(sb.backgroundColor!.resolve({}), f.fill);
        });

        test('$nom : cibles tactiles ≥ 48 dp', () {
          expect(t.filledButtonTheme.style!.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
          expect(t.outlinedButtonTheme.style!.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
          expect(t.textButtonTheme.style!.minimumSize!.resolve({})!.height, greaterThanOrEqualTo(48));
        });

        test('$nom : bouton « + » rond bleu ciel', () {
          expect(t.floatingActionButtonTheme.backgroundColor, s.secondaryContainer);
          expect(t.floatingActionButtonTheme.foregroundColor, s.onSecondaryContainer);
          expect(t.floatingActionButtonTheme.shape, isA<CircleBorder>());
        });

        test('$nom : message bref lisible, action lisible', () {
          final sn = t.snackBarTheme;
          expect(contrast(sn.contentTextStyle!.color!, sn.backgroundColor!), greaterThanOrEqualTo(4.5));
          expect(contrast(sn.actionTextColor!, sn.backgroundColor!), greaterThanOrEqualTo(4.5));
        });

        test('$nom : onglets soulignés en primaire', () {
          expect(t.tabBarTheme.indicatorColor, s.primary);
          expect(contrast(t.tabBarTheme.unselectedLabelColor!, s.surface), greaterThanOrEqualTo(4.5));
        });
      }
    });

    test('police Nunito', () => expect(clair.textTheme.bodyLarge!.fontFamily, 'Nunito'));

    test('aucun orange décoratif dans le schéma', () {
      double hue(Color c) => HSLColor.fromColor(c).hue;
      for (final c in [clair.colorScheme.primary, clair.colorScheme.secondary, clair.colorScheme.tertiary]) {
        expect(hue(c), isNot(inInclusiveRange(20, 60)));
      }
    });
  });

  test('libellé de version', () {
    expect(versionLabel('2026-08'), 'août 2026');
    expect(versionLabel('2027-02'), 'février 2027');
    expect(versionLabel('n/a'), 'n/a');
  });

  test('réglages : URL du manifeste', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await Settings.load();
    expect(s.manifestUrl, Settings.buildManifestUrl);
    await s.setManifestUrl('https://maj.example.dz/manifest.json');
    expect((await Settings.load()).manifestUrl, 'https://maj.example.dz/manifest.json');
    expect(() => s.setManifestUrl('http://non-securise.dz/m.json'), throwsArgumentError);
    await s.setManifestUrl('');
    expect((await Settings.load()).manifestUrl, '');
    expect(Settings.validBuildUrl('http://maj.dz/m.json'), '');
    expect(Settings.validBuildUrl('https://maj.dz/m.json'), 'https://maj.dz/m.json');
  });
}

