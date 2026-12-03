import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contraste calculé à partir des styles, pas d'une capture : couleur de chaque texte affiché (spans compris)
/// contre le premier fond opaque de ses ancêtres (Material, décoration, ColoredBox), fonds translucides mélangés.
/// Seuils WCAG AA : 4,5:1, ou 3:1 pour un texte grand (18 pt = 24 dp, ou 14 pt = 18,7 dp en gras), police agrandie comprise.
List<String> contrastesInsuffisants(WidgetTester tester) {
  final fautes = <String>[];
  final echelle = MediaQuery.textScalerOf(tester.element(find.byType(Scaffold).first)).scale(1);
  // Les icônes (glyphes) relèvent du seuil 3:1 des éléments graphiques : hors de ce contrôle.
  final icones = find.descendant(of: find.byType(Icon), matching: find.byType(RichText)).evaluate().toSet();
  for (final e in find.byType(RichText).evaluate()) {
    if (icones.contains(e) || _masque(e)) continue;
    final w = e.widget as RichText;
    final fond = _fond(e);
    if (fond == null) continue;
    void visite(InlineSpan span, TextStyle parent) {
      final style = parent.merge(span.style);
      if (span is TextSpan && (span.text?.trim().isNotEmpty ?? false) && style.color != null) {
        final couleur = Color.alphaBlend(style.color!, fond);
        final taille = (style.fontSize ?? 14) * echelle;
        final gras = (style.fontWeight ?? FontWeight.normal).index >= FontWeight.w700.index;
        final seuil = taille >= 24 || (taille >= 18.66 && gras) ? 3.0 : 4.5;
        final r = ratio(couleur, fond);
        if (r < seuil) fautes.add('« ${span.text!.trim()} » : ${r.toStringAsFixed(2)}:1 < $seuil');
      }
      if (span is TextSpan) {
        for (final c in span.children ?? const <InlineSpan>[]) {
          visite(c, style);
        }
      }
    }

    visite(w.text, const TextStyle());
  }
  return fautes;
}

double ratio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

/// Fond effectif sous [e] ; null si rien d'opaque n'est trouvé.
Color? _fond(Element e) {
  final couches = <Color>[];
  Color? opaque;
  e.visitAncestorElements((a) {
    final w = a.widget;
    final c = switch (w) {
      Material(type: MaterialType.transparency) => null,
      Material(:final color?) => color,
      DecoratedBox(decoration: BoxDecoration(:final color?)) => color,
      ColoredBox(:final color) => color,
      InputDecorator(decoration: InputDecoration(filled: true, :final fillColor?)) => fillColor,
      _ => null,
    };
    if (c == null || c.a == 0) return true;
    if (c.a >= 1) {
      opaque = c;
      return false;
    }
    couches.add(c);
    return true;
  });
  if (opaque == null) return null;
  var fond = opaque!;
  for (final c in couches.reversed) {
    fond = Color.alphaBlend(c, fond);
  }
  return fond;
}

/// Texte invisible : indice d'un champ déjà rempli, fondu à 0.
bool _masque(Element e) {
  var masque = false;
  e.visitAncestorElements((a) {
    masque = switch (a.widget) {
      Opacity(:final opacity) => opacity == 0,
      FadeTransition(:final opacity) => opacity.value == 0,
      Visibility(:final visible) => !visible,
      _ => false,
    };
    return !masque;
  });
  return masque;
}
