import 'package:flutter/material.dart';

import '../../data/equivalents.dart';
import '../../data/ordonnance.dart';
import '../../data/product.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../shell_scope.dart';

/// Ajoute [p] à l'ordonnance en cours. Produit retiré : feuille des équivalents en vigueur d'abord (écran 3b).
/// Confirme par un message « X ajouté · Voir l'analyse » (écran 3c).
/// Renvoie vrai si un produit a été ajouté (lui ou l'équivalent choisi).
Future<bool> ajouterALAnalyse(BuildContext context, Product p) async {
  final o = Services.of(context).ordonnance;
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final voir = voirAnalyseDepuis(context);
  var choix = p;
  if (p.statut == ProductStatus.retire) {
    final r = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => FeuilleRetire(p),
    );
    if (r == null) return false;
    choix = r;
  }
  final resultat = o.ajouter(choix);
  final message = switch (resultat) {
    AjoutResultat.ajoute => l.addedSnack(choix.marque),
    AjoutResultat.dejaPresent => l.alreadyInAnalysis(choix.marque),
    AjoutResultat.complete => l.ordonnanceFull,
  };
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: SnackBarAction(label: l.seeAnalysis, onPressed: voir)));
  return resultat == AjoutResultat.ajoute;
}

/// Action « Voir l'analyse » : onglet Analyse à sa racine dans la coque ; sinon retour au premier écran.
VoidCallback voirAnalyseDepuis(BuildContext context) {
  final shell = ShellScope.maybeOf(context);
  final navigator = Navigator.of(context);
  return () => shell != null ? shell.showAnalysis() : navigator.popUntil((r) => r.isFirst);
}

/// Écran 3b : le produit est retiré ; on propose ses équivalents en vigueur au même dosage.
class FeuilleRetire extends StatelessWidget {
  const FeuilleRetire(this.p, {super.key});

  final Product p;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final o = Services.of(context).ordonnance;
    final equivalents = equivalentsOf(Services.of(context).store.db, p).activeSameDosage;
    final details = [
      p.dateRetrait != null ? l.retiredOn(shortDate(p.dateRetrait!)) : l.retiredUndated,
      if (p.motifRetrait != null) p.motifRetrait!,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 0, 18, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card.filled(
          margin: EdgeInsets.zero,
          color: s.errorContainer,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.block, color: s.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(
                    header: true,
                    child: Text(l.retiredSheetTitle(p.marque),
                        style: theme.textTheme.titleMedium!.copyWith(color: s.onErrorContainer, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 2),
                  Text(details.join(' · '), style: theme.textTheme.bodyMedium!.copyWith(color: s.onErrorContainer)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Text(l.activeEquivalents, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(noBreakAfterSlash('${p.dci} · ${p.dosage} · ${l.codeDciLabel(p.codeDci)}'),
            style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
        const SizedBox(height: 10),
        if (equivalents.isEmpty)
          Text(l.noActiveEquivalent, style: theme.textTheme.bodyMedium)
        else
          for (final e in equivalents)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: DecoratedBox(
                decoration: BoxDecoration(border: Border.all(color: s.outlineVariant), borderRadius: BorderRadius.circular(14)),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 6, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.marque, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
                        Text(e.forme, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
                      ]),
                    ),
                    if (o.contient(e.id))
                      _Ajoute(l.added)
                    else
                      Tooltip(
                        message: l.addInstead(e.marque),
                        excludeFromSemantics: true,
                        child: Semantics(
                          label: l.addInstead(e.marque),
                          button: true,
                          excludeSemantics: true,
                          child: FilledButton.tonalIcon(
                            onPressed: () => Navigator.pop(context, e),
                            icon: const Icon(Icons.add),
                            label: Text(l.addShort),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => Navigator.pop(context, p), child: Text(l.addAnyway(p.marque), textAlign: TextAlign.center)),
        const SizedBox(height: 4),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.undo)),
      ]),
    );
  }
}

class _Ajoute extends StatelessWidget {
  const _Ajoute(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.check, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 4),
        Text(label, style: theme.textTheme.labelLarge!.copyWith(color: theme.colorScheme.primary, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// Bouton d'une ligne de résultat en mode ajout : « + » rond, ou « Ajouté ».
class BoutonAjoutLigne extends StatelessWidget {
  const BoutonAjoutLigne(this.p, {super.key, this.onAjoute});

  final Product p;

  /// Appelé après un ajout réussi (recherche d'ajout : champ remis à zéro).
  final VoidCallback? onAjoute;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final o = Services.of(context).ordonnance;
    if (o.contient(p.id)) return _Ajoute(l.added);
    final s = Theme.of(context).colorScheme;
    return IconButton.filled(
      tooltip: p.statut == ProductStatus.retire ? l.addProductRetired(p.marque) : l.addProduct(p.marque),
      style: IconButton.styleFrom(backgroundColor: s.secondaryContainer, foregroundColor: s.onSecondaryContainer),
      onPressed: () async {
        if (await ajouterALAnalyse(context, p)) onAjoute?.call();
      },
      icon: const Icon(Icons.add),
    );
  }
}
