import 'package:flutter/material.dart';

import '../../data/analyse.dart';
import '../../data/ordonnance.dart';
import '../../data/product.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import '../format.dart';
import '../product/product_screen.dart';
import '../widgets/status_chip.dart';
import 'detail_screen.dart';
import 'interactions_tab.dart';
import 'niveaux.dart';

/// Écran E : fiche d'un médicament ouverte depuis l'analyse. Identité, alertes du produit dans cette ordonnance,
/// « Retirer de l'analyse ». Conseils patient masqués tant que l'API ne les sert pas (aucun texte inventé).
class FicheAnalyse extends StatelessWidget {
  const FicheAnalyse({super.key, required this.productId, required this.filtre});

  final String productId;
  final ValueNotifier<Niveau?> filtre;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final services = Services.of(context);
    final o = services.ordonnance;
    return ListenableBuilder(
      listenable: Listenable.merge([o, services.store]),
      builder: (context, _) {
        final p = services.store.db.productById(productId);
        if (p == null) return ProductScreen(productId: productId); // produit absent : message de la fiche
        return Scaffold(
          appBar: AppBar(
            title: Text(p.marque, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: l.ficheComplete,
                icon: const Icon(Icons.article_outlined),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => ProductScreen(productId: productId))),
              ),
            ],
          ),
          body: ListView(padding: const EdgeInsetsDirectional.fromSTEB(0, 8, 0, 24), children: [
            _Identite(p),
            _Section(titre: l.dansCetteOrdonnance, children: [_Alertes(p, o, filtre)]),
            _Section(titre: l.tabEffets, children: [
              Text(l.effetsBientot, style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
            if (o.contient(p.id))
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
                child: OutlinedButton.icon(
                  onPressed: () => _retirer(context, o, p),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(l.removeFromAnalysis),
                ),
              ),
          ]),
        );
      },
    );
  }

  /// Retire le produit, revient à l'ordonnance et propose « Annuler ».
  void _retirer(BuildContext context, Ordonnance o, Product p) {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final r = o.retirer(p.id);
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (r == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l.removedFromAnalysis(p.marque)),
        action: SnackBarAction(label: l.undo, onPressed: () => o.annuler(r)),
      ));
  }
}

class _Identite extends StatelessWidget {
  const _Identite(this.p);

  final Product p;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final liste = listeLabel(l, p.liste);
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p.marque, style: theme.textTheme.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(children: [
              TextSpan(text: noBreakAfterSlash(
                  '${p.dosage.isEmpty ? l.dosageUnknown : p.dosage} · ${p.forme} · ${p.conditionnement} · ')),
              TextSpan(text: p.dci, style: TextStyle(color: s.primary, fontWeight: FontWeight.w700)),
            ]),
            style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            StatusChip(p.statut, showActive: true),
            if (liste != null)
              Container(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(border: Border.all(color: s.outlineVariant), borderRadius: BorderRadius.circular(10)),
                child: Text(liste, style: theme.textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w700)),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.titre, required this.children});

  final String titre;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            header: true,
            child: Text(titre, style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          ...children,
        ]),
      ),
    );
  }
}

/// Alertes qui concernent ce produit dans l'ordonnance, du plus grave au moins grave.
class _Alertes extends StatelessWidget {
  const _Alertes(this.p, this.o, this.filtre);

  final Product p;
  final Ordonnance o;
  final ValueNotifier<Niveau?> filtre;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final discret = theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (!o.contient(p.id)) return Text(l.pasDansOrdonnance, style: discret);
    return switch (o.analyse) {
      AnalyseInactive() => Text(l.addSecond, style: discret),
      AnalyseEnCours() => Row(children: [
          const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Text(l.analysisRunning, style: discret),
        ]),
      AnalyseEchec(:final echec) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(apiFailureMessage(l, echec), style: theme.textTheme.bodyMedium),
          TextButton.icon(onPressed: o.reanalyser, icon: const Icon(Icons.refresh), label: Text(l.retry)),
        ]),
      AnalyseTerminee(:final resultat) => _Resultat(p, o, resultat, filtre),
    };
  }
}

class _Resultat extends StatelessWidget {
  const _Resultat(this.p, this.o, this.r, this.filtre);

  final Product p;
  final Ordonnance o;
  final ResultatAnalyse r;
  final ValueNotifier<Niveau?> filtre;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final alertes = [
      for (final a in r.alertes)
        if (a.produitA.id == p.id || a.produitB.id == p.id) a,
    ]..sort((a, b) => a.niveau.index.compareTo(b.niveau.index));
    final propre = noteProduit(l, r, p.id);
    final autresNonVerifies = {...r.inconnus, for (final n in r.nonVerifiables) n.id}..remove(p.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (propre != null) ...[
        Text(propre, style: theme.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(l.absenceAlerte, style: theme.textTheme.bodyMedium),
      ] else if (alertes.isEmpty) ...[
        if (autresNonVerifies.isEmpty && !r.alertes.any((a) => a.liaisonAVerifier))
          Text(l.aucuneAvecAutres, style: theme.textTheme.bodyMedium)
        else ...[
          Text(l.aucuneAvecVerifies, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(l.absenceAlerte, style: theme.textTheme.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
        ],
      ],
      for (final a in alertes) ...[
        if (propre != null) const SizedBox(height: 8),
        _LigneAlerte(a, p, o, onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => DetailInteractions(o, filtre: filtre)))),
        const SizedBox(height: 8),
      ],
    ]);
  }
}

class _LigneAlerte extends StatelessWidget {
  const _LigneAlerte(this.a, this.p, this.o, {required this.onTap});

  final Alerte a;
  final Product p;
  final Ordonnance o;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ton = niveauTon(context, a.niveau);
    final autre = a.produitA.id == p.id ? a.produitB : a.produitA;
    final niveau = a.niveau == Niveau.incertain ? '${l.niveauIncertain} (${a.libelle})' : niveauLibelle(l, a.niveau);
    final radius = BorderRadius.circular(12);
    return Material(
      color: ton.fond,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 6, 6),
            child: Row(children: [
              PastilleNiveau(a.niveau),
              const SizedBox(width: 10),
              Expanded(
                child: Text(l.niveauAvec(niveau, marqueDe(o, autre.id, autre.marque)),
                    style: theme.textTheme.bodyMedium!.copyWith(color: ton.texte, fontWeight: FontWeight.w700)),
              ),
              Icon(Icons.chevron_right, color: ton.texte),
            ]),
          ),
        ),
      ),
    );
  }
}
