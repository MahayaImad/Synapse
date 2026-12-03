import 'package:flutter/material.dart';

import '../../data/analyse.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// Sigle affiché dans la pastille.
String niveauSigle(Niveau n) => switch (n) {
      Niveau.ci => 'CI',
      Niveau.ad => 'AD',
      Niveau.pe => 'PE',
      Niveau.apc => 'APC',
      Niveau.incertain => '?',
    };

String niveauLibelle(AppLocalizations l, Niveau n) => switch (n) {
      Niveau.ci => l.niveauCi,
      Niveau.ad => l.niveauAd,
      Niveau.pe => l.niveauPe,
      Niveau.apc => l.niveauApc,
      Niveau.incertain => l.niveauIncertain,
    };

/// Libellé court des boutons de filtre (« Déconseillée »).
String niveauCourt(AppLocalizations l, Niveau n) => n == Niveau.ad ? l.niveauAdCourt : niveauLibelle(l, n);

String groupeTitre(AppLocalizations l, Niveau n, int nombre) => switch (n) {
      Niveau.ci => l.groupeCi(nombre),
      Niveau.ad => l.groupeAd(nombre),
      Niveau.pe => l.groupePe(nombre),
      Niveau.apc => l.groupeApc(nombre),
      Niveau.incertain => l.groupeIncertain(nombre),
    };

/// Couleurs du niveau ; « incertain » en neutre (jamais une couleur de gravité).
SeverityTone niveauTon(BuildContext context, Niveau n) {
  final theme = Theme.of(context);
  final g = n.gravite;
  if (g != null) return theme.extension<SeverityColors>()!.of(g);
  final s = theme.colorScheme;
  return SeverityTone(pastille: s.onSurfaceVariant, surPastille: s.surface, fond: s.surfaceContainerHigh, texte: s.onSurface);
}

/// Pastille de niveau : sigle blanc sur la couleur du niveau.
class PastilleNiveau extends StatelessWidget {
  const PastilleNiveau(this.niveau, {super.key, this.texte});

  final Niveau niveau;

  /// Remplace le sigle (ex. un nombre).
  final String? texte;

  @override
  Widget build(BuildContext context) {
    final ton = niveauTon(context, niveau);
    // Hauteur donnée par le texte et le remplissage : sigle centré à toutes les tailles de police.
    return Container(
      constraints: const BoxConstraints(minWidth: 34),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(color: ton.pastille, borderRadius: BorderRadius.circular(13)),
      child: Text(texte ?? niveauSigle(niveau),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelMedium!.copyWith(color: ton.surPastille, fontWeight: FontWeight.w800)),
    );
  }
}

/// Mention courte sous un produit dont les interactions n'ont pas été vérifiées ; null s'il l'a été.
String? noteProduit(AppLocalizations l, ResultatAnalyse r, String id) {
  if (r.inconnus.contains(id)) return l.inconnuServeur;
  for (final n in r.nonVerifiables) {
    if (n.id != id) continue;
    return switch (n.couverture) {
      Couverture.aucune => l.nonVerifAucune,
      Couverture.partielle => l.nonVerifPartielle(n.manquants.join(', ')),
      Couverture.liaisonAVerifier => l.nonVerifLiaison,
      Couverture.autre => l.nonVerifAutre(n.couvertureTexte),
    };
  }
  return null;
}

/// Pourquoi un produit n'a pas été vérifié (après « MARQUE : »).
String raisonNonVerifie(AppLocalizations l, NonVerifiable n) => switch (n.couverture) {
      Couverture.aucune => l.noteAucune,
      Couverture.partielle => l.notePartielle(n.manquants.join(', ')),
      Couverture.liaisonAVerifier => l.noteLiaison,
      Couverture.autre => l.noteAutre(n.couvertureTexte),
    };

/// Encadré des produits non vérifiés ; rappelle que l'absence d'alerte n'est pas l'absence d'interaction.
class NoteNonVerifies extends StatelessWidget {
  const NoteNonVerifies(this.resultat, {super.key, required this.marques});

  final ResultatAnalyse resultat;

  /// Marque d'un identifiant de l'ordonnance (les inconnus ne sont connus que par leur identifiant).
  final String Function(String id) marques;

  static bool utile(ResultatAnalyse r) => r.nonVerifiables.isNotEmpty || r.inconnus.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final style = theme.textTheme.bodyMedium!.copyWith(color: s.onSurface, height: 1.4);
    final lignes = [
      for (final n in resultat.nonVerifiables) (n.marque, raisonNonVerifie(l, n)),
      for (final id in resultat.inconnus) (marques(id), l.noteInconnu),
    ];
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: s.surfaceContainerLow,
          border: Border.all(color: s.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.info_outline, size: 20, color: s.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (marque, raison) in lignes)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 4),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: marque, style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: ' : $raison'),
                  ]), style: style),
                ),
              Text(l.absenceAlerte, style: style.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Pied commun : source et version des données, rappel que la décision reste au pharmacien.
class PiedSource extends StatelessWidget {
  const PiedSource(this.resultat, {super.key, this.child});

  final ResultatAnalyse resultat;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: s.surfaceContainerLowest, border: Border(top: BorderSide(color: s.outlineVariant))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (child case final c?) ...[c, const SizedBox(height: 8)],
            Text('${resultat.source} · ${resultat.avertissement}',
                textAlign: TextAlign.center, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

/// Contenu défilant suivi du pied [pied] (source, action) : pied fixe en bas de l'écran ; avec une police
/// agrandie, il défile en fin de contenu pour laisser la place à la lecture (la source reste affichée).
class AvecPied extends StatelessWidget {
  const AvecPied({super.key, required this.padding, required this.children, required this.pied,
      this.crossAxisAlignment = CrossAxisAlignment.stretch});

  final EdgeInsetsGeometry padding;
  final List<Widget> children;
  final Widget pied;
  final CrossAxisAlignment crossAxisAlignment;

  static bool fixe(BuildContext context) => MediaQuery.textScalerOf(context).scale(14) <= 14 * 1.5;

  @override
  Widget build(BuildContext context) {
    final contenu = Padding(padding: padding, child: Column(crossAxisAlignment: crossAxisAlignment, children: children));
    if (!fixe(context)) return ListView(padding: EdgeInsets.zero, children: [contenu, pied]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: SingleChildScrollView(child: contenu)),
      pied,
    ]);
  }
}
