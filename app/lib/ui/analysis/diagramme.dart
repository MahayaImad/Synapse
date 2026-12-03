import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/analyse.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'niveaux.dart';

/// Médicaments sur un cercle, reliés par une corde par couple et par niveau ; couleur et épaisseur = gravité.
/// Au plus [maximum] médicaments (au-delà, la liste remplace le diagramme).
class DiagrammeInteractions extends StatelessWidget {
  const DiagrammeInteractions({super.key, required this.produits, required this.alertes, required this.nonVerifies});

  static const maximum = 8;

  /// (identifiant, marque) dans l'ordre de l'ordonnance.
  final List<(String, String)> produits;

  /// Alertes à dessiner (déjà filtrées).
  final List<Alerte> alertes;

  /// Identifiants non vérifiés (non vérifiables, en partie, inconnus du serveur) → mention sous la marque.
  final Map<String, String> nonVerifies;

  /// Couples (dans l'ordre de la première alerte) → niveaux, du plus grave au moins grave.
  Map<(String, String), List<Niveau>> _couples() {
    final couples = <(String, String), Set<Niveau>>{};
    for (final a in alertes) {
      final inverse = (a.produitB.id, a.produitA.id);
      final cle = couples.containsKey(inverse) ? inverse : (a.produitA.id, a.produitB.id);
      couples.putIfAbsent(cle, () => {}).add(a.niveau);
    }
    return {for (final e in couples.entries) e.key: (e.value.toList()..sort((a, b) => a.index.compareTo(b.index)))};
  }

  String _description(AppLocalizations l) {
    final marque = {for (final (id, m) in produits) id: m};
    final parts = [
      for (final MapEntry(key: (a, b), value: niveaux) in _couples().entries)
        l.diagrammePaire(marque[a] ?? a, marque[b] ?? b,
            niveaux.map((n) => niveauLibelle(l, n).toLowerCase()).join(' et ')),
      for (final (id, m) in produits)
        if (nonVerifies[id] case final mention?) '$m : $mention',
    ];
    return l.diagrammeSemantique(parts.isEmpty ? l.diagrammeVide : parts.join(' ; '));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final couples = _couples();
    final scaler = MediaQuery.textScalerOf(context);
    return Semantics(
      key: const Key('diagramme'),
      label: _description(l),
      image: true,
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, c) {
        final largeur = c.maxWidth;
        // Hauteur ajustée au cercle (le rayon est limité par la place des étiquettes de chaque côté).
        final marge = 34.0 * scaler.scale(1).clamp(1.0, 1.6);
        final hauteur = math.min(math.min(largeur * 0.82, 320.0), (largeur / 2 - _Peintre._place - 14) * 2 + 2 * marge + 16);
        return CustomPaint(
          size: Size(largeur, hauteur),
          painter: _Peintre(
            produits: produits,
            couples: couples,
            nonVerifies: nonVerifies,
            tons: {for (final n in Niveau.values) n: niveauTon(context, n)},
            noeud: theme.colorScheme.primary,
            contour: theme.colorScheme.outline,
            cercle: theme.colorScheme.secondaryContainer,
            fond: theme.colorScheme.surfaceContainerLowest,
            texte: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w800),
            texteDiscret: theme.textTheme.labelSmall!.copyWith(color: theme.colorScheme.onSurfaceVariant),
            scaler: scaler,
            direction: Directionality.of(context),
          ),
        );
      }),
    );
  }
}

class _Peintre extends CustomPainter {
  _Peintre({
    required this.produits,
    required this.couples,
    required this.nonVerifies,
    required this.tons,
    required this.noeud,
    required this.contour,
    required this.cercle,
    required this.fond,
    required this.texte,
    required this.texteDiscret,
    required this.scaler,
    required this.direction,
  });

  final List<(String, String)> produits;
  final Map<(String, String), List<Niveau>> couples;
  final Map<String, String> nonVerifies;
  final Map<Niveau, SeverityTone> tons;
  final Color noeud, contour, cercle, fond;
  final TextStyle texte, texteDiscret;
  final TextScaler scaler;
  final TextDirection direction;

  static double _epaisseur(Niveau n) => switch (n) {
        Niveau.ci => 11,
        Niveau.ad => 9,
        Niveau.pe => 7,
        Niveau.apc || Niveau.incertain => 4,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final marge = 34.0 * scaler.scale(1).clamp(1.0, 1.6);
    final rayon = math.min(size.width / 2 - _place - 14, size.height / 2 - marge);
    final n = produits.length;
    final position = <String, Offset>{};
    for (final (i, (id, _)) in produits.indexed) {
      final angle = -math.pi / 2 + 2 * math.pi * i / n;
      position[id] = centre + Offset(math.cos(angle), math.sin(angle)) * rayon;
    }

    canvas.drawCircle(centre, rayon, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = cercle);

    // Cordes : une par niveau d'un couple, de la plus légère à la plus grave (la plus grave dessus).
    for (final MapEntry(key: (a, b), value: niveaux) in couples.entries) {
      final pa = position[a], pb = position[b];
      if (pa == null || pb == null) continue;
      final milieu = (pa + pb) / 2;
      for (final (k, niveau) in niveaux.reversed.indexed) {
        final courbure = 0.15 + 0.3 * k;
        final controle = Offset.lerp(centre, milieu, courbure)!;
        final chemin = Path()
          ..moveTo(pa.dx, pa.dy)
          ..quadraticBezierTo(controle.dx, controle.dy, pb.dx, pb.dy);
        canvas.drawPath(chemin, Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = _epaisseur(niveau)
          ..color = tons[niveau]!.pastille);
      }
    }

    for (final (id, marque) in produits) {
      final p = position[id]!;
      final mention = nonVerifies[id];
      final douteux = mention != null;
      if (douteux) {
        canvas.drawCircle(p, 9, Paint()..color = fond);
        canvas.drawCircle(p, 9, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = contour);
      } else {
        canvas.drawCircle(p, 9, Paint()..color = noeud);
      }
      _etiquette(canvas, centre, p, marque, mention);
    }
  }

  void _etiquette(Canvas canvas, Offset centre, Offset p, String marque, String? mention) {
    final dx = p.dx - centre.dx, dy = p.dy - centre.dy;
    final haut = dy < -1 && dx.abs() < 1;
    final bas = dy > 1 && dx.abs() < 1;
    final style = mention == null ? texte : texte.copyWith(color: texteDiscret.color, fontWeight: FontWeight.w700);
    final tp = TextPainter(
      text: TextSpan(children: [
        TextSpan(text: marque, style: style),
        if (mention != null) TextSpan(text: '\n$mention', style: texteDiscret),
      ]),
      textDirection: direction,
      textScaler: scaler,
      maxLines: mention == null ? 2 : 3,
      ellipsis: '…',
      // Pas de coupure au milieu d'un mot : la marque est réduite si un mot ne tient pas sur la ligne.
      textAlign: haut || bas ? TextAlign.center : (dx > 0 ? TextAlign.left : TextAlign.right),
    )..layout(maxWidth: _place);
    if (tp.didExceedMaxLines || _motCoupe(marque, style)) {
      tp.textScaler = TextScaler.linear(scaler.scale(1) * 0.82);
      tp.layout(maxWidth: _place);
    }
    final Offset coin;
    if (haut) {
      coin = Offset(p.dx - tp.width / 2, p.dy - 14 - tp.height);
    } else if (bas) {
      coin = Offset(p.dx - tp.width / 2, p.dy + 14);
    } else if (dx > 0) {
      coin = Offset(p.dx + 14, p.dy - tp.height / 2);
    } else {
      coin = Offset(p.dx - 14 - tp.width, p.dy - tp.height / 2);
    }
    tp.paint(canvas, coin);
  }

  /// Largeur réservée aux étiquettes de chaque côté du cercle.
  static const _place = 96.0;

  bool _motCoupe(String marque, TextStyle style) => marque.split(' ').any((mot) {
        final m = TextPainter(text: TextSpan(text: mot, style: style), textDirection: direction, textScaler: scaler)..layout();
        return m.width > _place;
      });

  @override
  bool shouldRepaint(_Peintre old) => true;
}
