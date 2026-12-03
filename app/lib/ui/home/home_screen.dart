import 'package:flutter/material.dart';

import '../../data/update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../shell_scope.dart';
import '../theme.dart';
import 'retraits_screen.dart';

/// Écran A : champ de recherche, tuiles vives vers les usages principaux, état des données.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = theme.extension<AccentColors>()!;
    final shell = ShellScope.maybeOf(context);
    final tuiles = [
      _Tuile(Icons.content_paste_search, a.bleu, l.tuileAnalyse, l.tuileAnalyseSous, () => shell?.showAnalysis()),
      _Tuile(Icons.swap_horiz, a.turquoise, l.tuileEquivalents, l.tuileEquivalentsSous, () => shell?.showSearch()),
      _Tuile(Icons.photo_camera_outlined, a.violet, l.tuilePhoto, l.tuilePhotoSous, () => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.comingSoon)))),
      _Tuile(Icons.block, a.vert, l.tuileRetraits, l.tuileRetraitsSous, () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const RetraitsScreen()))),
    ];
    // Deux colonnes ; une seule quand la police agrandie ne laisse plus la place aux libellés.
    final colonnes = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.5 ? 1 : 2;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(l.appTitle, style: theme.textTheme.headlineSmall!.copyWith(
            color: theme.appBarTheme.foregroundColor, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
        actions: [
          IconButton(tooltip: l.about, icon: const Icon(Icons.info_outline), onPressed: () => shell?.showAbout()),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 24), children: [
        _ChampRecherche(onTap: () => shell?.showSearch()),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(l.essentiels, style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < tuiles.length; i += colonnes) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = i; j < i + colonnes; j++) ...[
                if (j > i) const SizedBox(width: 12),
                Expanded(child: j < tuiles.length ? tuiles[j] : const SizedBox.shrink()),
              ],
            ]),
          ),
        ],
        const SizedBox(height: 24),
        _Donnees(onTap: () => shell?.showAbout()),
      ]),
    );
  }
}

/// Faux champ : ouvre l'onglet Recherche, saisie prête.
class _ChampRecherche extends StatelessWidget {
  const _ChampRecherche({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      label: '${l.navSearch} : ${l.homeSearch}',
      excludeSemantics: true,
      child: Material(
        color: s.surfaceContainerLowest,
        elevation: 1,
        shadowColor: s.shadow.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: s.primary.withValues(alpha: 0.6))),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 12, 8),
              child: Row(children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: s.primary,
                  child: Icon(Icons.search, size: 22, color: s.onPrimary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(l.homeSearch, style: theme.textTheme.bodyLarge!.copyWith(color: s.onSurfaceVariant)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tuile extends StatelessWidget {
  const _Tuile(this.icone, this.couleur, this.titre, this.sousTitre, this.onTap);

  final IconData icone;
  final Color couleur;
  final String titre;
  final String sousTitre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final a = theme.extension<AccentColors>()!;
    final radius = BorderRadius.circular(16);
    return MergeSemantics(
      child: Material(
        color: s.surfaceContainerLowest,
        elevation: 1,
        shadowColor: s.shadow.withValues(alpha: 0.3),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 16, 14, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: couleur, borderRadius: BorderRadius.circular(14)),
                child: Icon(icone, size: 26, color: a.surAccent),
              ),
              const SizedBox(height: 10),
              Text(titre, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800, height: 1.25)),
              const SizedBox(height: 4),
              Text(sousTitre, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Version et taille de la nomenclature installée ; « à jour » seulement après une vérification réussie.
class _Donnees extends StatelessWidget {
  const _Donnees({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final services = Services.of(context);
    final radius = BorderRadius.circular(16);
    return ListenableBuilder(
      listenable: services.store,
      builder: (context, _) {
        final m = services.store.meta;
        final aJour = switch (services.updates.last?.outcome) {
          UpdateOutcome.upToDate || UpdateOutcome.updated => true,
          _ => false,
        };
        return MergeSemantics(
          child: Material(
            color: s.surfaceContainerLowest,
            elevation: 1,
            shadowColor: s.shadow.withValues(alpha: 0.3),
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.all(14),
                child: Row(children: [
                  Icon(aJour ? Icons.verified_outlined : Icons.sync, size: 26, color: s.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(aJour ? l.donneesAJour : l.donneesInstallees,
                          style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(l.donneesDetail(versionLabel(m.version), milliers(m.products)),
                          style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant)),
                    ]),
                  ),
                  Icon(Icons.chevron_right, color: s.onSurfaceVariant),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
