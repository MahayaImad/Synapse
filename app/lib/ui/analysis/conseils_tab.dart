import 'package:flutter/material.dart';

import '../../data/conseils.dart';
import '../../data/ordonnance.dart';
import '../../l10n/app_localizations.dart';
import '../api_messages.dart';
import '../axone/fiche_vidal_screen.dart';
import '../theme.dart';
import 'interactions_tab.dart' show marqueDe;
import 'niveaux.dart' show AvecPied;

/// Onglet Conseils : conseils au patient rédigés à l'avance à partir des fiches VIDAL, par médicament, en français ou
/// en arabe, chacun renvoyant à ses passages. Démonstration : conseils « à valider », signalés par un bandeau.
class ConseilsTab extends StatelessWidget {
  const ConseilsTab(this.o, {super.key, required this.onAjouter});

  final Ordonnance o;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (o.produits.isEmpty) return _Vide(onAjouter: onAjouter);
    final etat = o.conseils;
    // Onglet affiché : les conseils sont chargés maintenant, puis tenus à jour à chaque changement de l'ordonnance.
    if (etat is ChargementAttente<ResultatConseils>) WidgetsBinding.instance.addPostFrameCallback((_) => o.suivreConseils());
    return switch (etat) {
      ChargementAttente() || ChargementEnCours() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l.conseilsChargement, style: theme.textTheme.bodyLarge),
          ]),
        ),
      ChargementEchec(:final echec) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text(apiFailureMessage(l, echec), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: o.rechargerConseils, icon: const Icon(Icons.refresh), label: Text(l.retry)),
            ]),
          ),
        ),
      ChargementTermine(:final resultat) => _Conseils(o, resultat),
    };
  }
}

(IconData, String) themeConseil(AppLocalizations l, ThemeConseil t) => switch (t) {
      ThemeConseil.prise => (Icons.schedule, l.themePrise),
      ThemeConseil.information => (Icons.info_outline, l.themeInformation),
      ThemeConseil.mesures => (Icons.checklist, l.themeMesures),
      ThemeConseil.alimentation => (Icons.restaurant, l.themeAlimentation),
      ThemeConseil.conduite => (Icons.directions_car_outlined, l.themeConduite),
      ThemeConseil.soleil => (Icons.wb_sunny_outlined, l.themeSoleil),
      ThemeConseil.alerte => (Icons.report_outlined, l.themeAlerte),
      ThemeConseil.surveillance => (Icons.monitor_heart_outlined, l.themeSurveillance),
      ThemeConseil.grossesse => (Icons.pregnant_woman, l.themeGrossesse),
    };

class _Conseils extends StatefulWidget {
  const _Conseils(this.o, this.r);

  final Ordonnance o;
  final ResultatConseils r;

  @override
  State<_Conseils> createState() => _ConseilsState();
}

class _ConseilsState extends State<_Conseils> {
  var _arabe = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final r = widget.r;
    return AvecPied(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 16),
      pied: _Pied(r),
      children: [
        if (r.aValider) ...[
          DecoratedBox(
            decoration: BoxDecoration(color: s.tertiaryContainer, borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 1, end: 8),
                  child: Icon(Icons.fact_check_outlined, size: 20, color: s.onTertiaryContainer),
                ),
                Expanded(
                  child: Text(l.conseilsAValider,
                      style: theme.textTheme.bodyMedium!.copyWith(color: s.onTertiaryContainer)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          label: l.conseilsLangue,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(l.conseilsFrancais)),
              ButtonSegment(value: true, label: Text(l.conseilsArabe)),
            ],
            selected: {_arabe},
            onSelectionChanged: (v) => setState(() => _arabe = v.single),
          ),
        ),
        const SizedBox(height: 12),
        if (r.inconnus.isNotEmpty) ...[
          Text(l.conseilsInconnus(r.inconnus.length), style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant)),
          const SizedBox(height: 8),
        ],
        for (final p in r.produits) ...[
          _CarteProduit(p, marque: marqueDe(widget.o, p.id, p.marque), arabe: _arabe),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _CarteProduit extends StatelessWidget {
  const _CarteProduit(this.p, {required this.marque, required this.arabe});

  final ProduitConseils p;
  final String marque;
  final bool arabe;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: s.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: s.outlineVariant)),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(header: true, child: Text(marque, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800))),
          const SizedBox(height: 6),
          if (p.conseils.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Text(l.conseilsAucun, style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant)),
            )
          else
            for (final c in p.conseils) _LigneConseil(c, marque: marque, arabe: arabe),
        ]),
      ),
    );
  }
}

class _LigneConseil extends StatelessWidget {
  const _LigneConseil(this.c, {required this.marque, required this.arabe});

  final ConseilPatient c;
  final String marque;
  final bool arabe;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final (icone, libelle) = themeConseil(l, c.theme);
    final arabeDispo = arabe && c.texteAr.isNotEmpty;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 2, end: 10),
          child: ExcludeSemantics(child: Icon(icone, size: 22, color: s.primary)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(libelle, style: theme.textTheme.labelLarge!.copyWith(color: s.primary)),
            const SizedBox(height: 2),
            // Texte français de gauche à droite, arabe de droite à gauche, quelle que soit la langue de l'interface
            Directionality(
              textDirection: arabeDispo ? TextDirection.rtl : TextDirection.ltr,
              child: SizedBox(
                width: double.infinity,
                child: Text(arabeDispo ? c.texteAr : c.texteFr, style: theme.textTheme.bodyLarge!.copyWith(height: 1.4)),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final (i, src) in c.sources.indexed) _Renvoi(i, src, marque: marque),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Renvoi vers le passage VIDAL d'un conseil : ouvre la fiche au passage.
class _Renvoi extends StatelessWidget {
  const _Renvoi(this.i, this.src, {required this.marque});

  final int i;
  final SourceConseil src;
  final String marque;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Semantics(
      link: true,
      label: l.conseilsSource(i + 1, src.rubriqueTitre),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => ouvrirFicheVidal(context,
            groupe: src.groupe, marques: marque, rubrique: src.rubrique, passage: src.texte),
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            child: Container(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: s.primaryContainer, borderRadius: BorderRadius.circular(8)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.menu_book_outlined, size: 14, color: s.onPrimaryContainer),
                const SizedBox(width: 4),
                Text('${i + 1}',
                    style: theme.textTheme.labelLarge!.copyWith(color: s.onPrimaryContainer, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Pied extends StatelessWidget {
  const _Pied(this.r);

  final ResultatConseils r;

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
          child: Text('${r.source} · ${r.avertissement}',
              textAlign: TextAlign.center, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
        ),
      ),
    );
  }
}

class _Vide extends StatelessWidget {
  const _Vide({required this.onAjouter});

  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = theme.extension<AccentColors>()!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 32, vertical: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 57,
              backgroundColor: a.vert,
              child: Icon(Icons.tips_and_updates_outlined, size: 52, color: a.surAccent),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.conseilsVideTitre, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.conseilsVideTexte,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(onPressed: onAjouter, icon: const Icon(Icons.add), label: Text(l.addMedicine)),
            ),
          ),
        ]),
      ),
    );
  }
}
