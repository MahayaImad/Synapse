import 'package:flutter/material.dart';

import '../../data/analyse.dart';
import '../../data/ordonnance.dart';
import '../../l10n/app_localizations.dart';
import '../api_messages.dart';
import '../theme.dart';
import 'detail_screen.dart';
import 'diagramme.dart';
import 'niveaux.dart';

/// Nom affiché d'un produit de l'ordonnance : la marque, suivie du dosage si une autre présentation de la même
/// marque est dans l'ordonnance (« AMLOR 5MG × AMLOR 10MG ») ; [repli] s'il n'y est plus.
String marqueDe(Ordonnance o, String id, [String? repli]) {
  for (final p in o.produits) {
    if (p.id != id) continue;
    final homonyme = o.produits.any((q) => q.id != id && q.marque == p.marque);
    return homonyme && p.dosage.isNotEmpty ? '${p.marque} ${p.dosage}' : p.marque;
  }
  return repli ?? id;
}

String coupleDe(AppLocalizations l, Ordonnance o, Alerte a) =>
    l.couple(marqueDe(o, a.produitA.id, a.produitA.marque), marqueDe(o, a.produitB.id, a.produitB.marque));

/// Filtre effectif : un niveau sans alerte n'est jamais appliqué.
Niveau? filtreEffectif(ResultatAnalyse r, Niveau? filtre) => filtre != null && r.compte(filtre) > 0 ? filtre : null;

List<Alerte> alertesFiltrees(ResultatAnalyse r, Niveau? filtre) {
  final f = filtreEffectif(r, filtre);
  return f == null ? r.alertes : [for (final a in r.alertes) if (a.niveau == f) a];
}

/// Onglet Interactions : vide (B), chargement, échec, synthèse avec diagramme (4) ou liste (4b).
class InteractionsTab extends StatelessWidget {
  const InteractionsTab(this.o, {super.key, required this.filtre, required this.onAjouter});

  final Ordonnance o;

  /// Niveau affiché seul ; null = tous. Partagé avec le détail (écran 5).
  final ValueNotifier<Niveau?> filtre;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return switch (o.analyse) {
      AnalyseInactive() => _Vide(onAjouter: onAjouter),
      AnalyseEnCours() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l.analysisRunning, style: theme.textTheme.bodyLarge),
          ]),
        ),
      AnalyseEchec(:final echec) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text(apiFailureMessage(l, echec), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: o.reanalyser, icon: const Icon(Icons.refresh), label: Text(l.retry)),
            ]),
          ),
        ),
      AnalyseTerminee(:final resultat) => ValueListenableBuilder(
          valueListenable: filtre,
          builder: (context, f, _) => _Synthese(o, resultat, filtre),
        ),
    };
  }
}

class _Synthese extends StatelessWidget {
  const _Synthese(this.o, this.r, this.filtre);

  final Ordonnance o;
  final ResultatAnalyse r;
  final ValueNotifier<Niveau?> filtre;

  String _marque(String id) => marqueDe(o, id);

  void _detail(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => DetailInteractions(o, filtre: filtre)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (r.alertes.isEmpty) return _Aucune(r, marque: _marque);
    final f = filtreEffectif(r, filtre.value);
    final alertes = alertesFiltrees(r, filtre.value);
    final liste = o.produits.length > DiagrammeInteractions.maximum;
    final grande = !AvecPied.fixe(context);
    final ci = [for (final a in r.alertes) if (a.niveau == Niveau.ci) a];
    final niveaux = [Niveau.ci, Niveau.ad, Niveau.pe, Niveau.apc, if (r.compte(Niveau.incertain) > 0) Niveau.incertain];
    return AvecPied(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 16),
        pied: PiedSource(r, child: FilledButton(onPressed: () => _detail(context), child: Text(l.voirDetail(alertes.length)))),
        children: [
          if (ci.isNotEmpty) ...[
            _BandeauCi(ci, o, onTap: () {
              filtre.value = Niveau.ci;
              _detail(context);
            }),
            const SizedBox(height: 12),
          ],
          Semantics(
            container: true,
            label: l.filtrerGravite,
            // Police agrandie : un niveau par ligne, libellés entiers (jamais coupés au milieu d'un mot).
            child: grande
                ? Column(children: [
                    for (final (i, n) in niveaux.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _BoutonNiveau(n, r.compte(n), f, filtre),
                    ],
                  ])
                : liste
                ? Row(children: [
                    for (final (i, n) in niveaux.indexed) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Expanded(child: _BoutonNiveau(n, r.compte(n), f, filtre, compact: true)),
                    ],
                  ])
                : Column(children: [
                    for (var i = 0; i < 4; i += 2) ...[
                      if (i > 0) const SizedBox(height: 8),
                      Row(children: [
                        Expanded(child: _BoutonNiveau(niveaux[i], r.compte(niveaux[i]), f, filtre)),
                        const SizedBox(width: 8),
                        Expanded(child: _BoutonNiveau(niveaux[i + 1], r.compte(niveaux[i + 1]), f, filtre)),
                      ]),
                    ],
                    if (niveaux.length > 4) ...[
                      const SizedBox(height: 8),
                      _BoutonNiveau(Niveau.incertain, r.compte(Niveau.incertain), f, filtre),
                    ],
                  ]),
          ),
          const SizedBox(height: 6),
          Text(liste ? l.listeAuLieuDiagramme(o.produits.length) : l.filtreAide,
              style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (liste)
            for (final a in alertes)
              Padding(padding: const EdgeInsetsDirectional.only(bottom: 8), child: _LigneAlerte(a, o, onTap: () => _detail(context)))
          else
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _detail(context),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 12, 8, 12),
                  child: Column(children: [
                    DiagrammeInteractions(
                      produits: [for (final p in o.produits) (p.id, marqueDe(o, p.id))],
                      alertes: alertes,
                      nonVerifies: {
                        for (final id in r.inconnus) id: l.nonVerifiableCourt,
                        for (final n in r.nonVerifiables)
                          n.id: n.couverture == Couverture.partielle ? l.verifieEnPartieCourt : l.nonVerifiableCourt,
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(l.diagrammeLegende,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  ]),
                ),
              ),
            ),
          if (NoteNonVerifies.utile(r)) ...[
            const SizedBox(height: 12),
            NoteNonVerifies(r, marques: _marque),
          ],
        ]);
  }
}

class _BandeauCi extends StatelessWidget {
  const _BandeauCi(this.ci, this.o, {required this.onTap});

  final List<Alerte> ci;
  final Ordonnance o;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ton = niveauTon(context, Niveau.ci);
    final premier = coupleDe(l, o, ci.first);
    return Semantics(
      liveRegion: true,
      child: Material(
        color: ton.pastille,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 10, 12),
            child: Row(children: [
              Icon(Icons.report_outlined, color: ton.surPastille),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l.ciBandeau(ci.length),
                      style: theme.textTheme.titleMedium!.copyWith(color: ton.surPastille, fontWeight: FontWeight.w800)),
                  Text(ci.length == 1 ? l.ciATraiter(premier) : l.ciAutres(premier, ci.length - 1),
                      style: theme.textTheme.bodyMedium!.copyWith(color: ton.surPastille)),
                ]),
              ),
              Icon(Icons.chevron_right, color: ton.surPastille),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Bouton de filtre d'un niveau : sigle, libellé, nombre. Grisé et inactif à 0.
class _BoutonNiveau extends StatelessWidget {
  const _BoutonNiveau(this.n, this.nombre, this.actuel, this.filtre, {this.compact = false});

  final Niveau n;
  final int nombre;
  final Niveau? actuel;
  final ValueNotifier<Niveau?> filtre;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final ton = niveauTon(context, n);
    final colore = nombre > 0 && (actuel == null || actuel == n);
    final choisi = actuel == n;
    final fond = colore ? ton.fond : s.surfaceContainerLow;
    final texte = colore ? ton.texte : s.onSurfaceVariant;
    final bord = colore ? BorderSide(color: ton.pastille, width: choisi ? 3 : 1.5) : BorderSide(color: s.outlineVariant);
    final radius = BorderRadius.circular(12);
    final style = theme.textTheme.labelLarge!.copyWith(color: texte, fontWeight: FontWeight.w700);
    final pastille = Container(
      constraints: const BoxConstraints(minWidth: 34, minHeight: 26),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: colore ? ton.pastille : s.surfaceContainerHighest, borderRadius: BorderRadius.circular(13)),
      child: Text(niveauSigle(n),
          textAlign: TextAlign.center,
          style: theme.textTheme.labelMedium!
              .copyWith(color: colore ? ton.surPastille : s.onSurfaceVariant, fontWeight: FontWeight.w800)),
    );
    return Semantics(
      key: Key('niveau-${n.name}'),
      button: true,
      selected: choisi,
      enabled: nombre > 0,
      label: l.niveauCompte(niveauLibelle(l, n), nombre),
      excludeSemantics: true,
      child: Material(
        color: fond,
        shape: RoundedRectangleBorder(borderRadius: radius, side: bord),
        child: InkWell(
          borderRadius: radius,
          onTap: nombre == 0 ? null : () => filtre.value = choisi ? null : n,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 54 : 48),
            child: Padding(
              padding: EdgeInsetsDirectional.fromSTEB(compact ? 4 : 8, 6, compact ? 4 : 12, 6),
              child: compact
                  ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(niveauSigle(n), style: style.copyWith(fontWeight: FontWeight.w800)),
                      Text('$nombre', style: theme.textTheme.titleMedium!.copyWith(color: texte, fontWeight: FontWeight.w800)),
                    ])
                  : Row(children: [
                      pastille,
                      const SizedBox(width: 8),
                      Expanded(child: Text(niveauCourt(l, n), style: style)),
                      const SizedBox(width: 4),
                      Text('$nombre', style: style.copyWith(fontWeight: FontWeight.w800)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ligne de la liste (au-delà de 8 médicaments) : sigle, couple, niveau.
class _LigneAlerte extends StatelessWidget {
  const _LigneAlerte(this.a, this.o, {required this.onTap});

  final Alerte a;
  final Ordonnance o;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
          child: Row(children: [
            PastilleNiveau(a.niveau),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(coupleDe(l, o, a),
                    style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
                Text(a.niveau == Niveau.incertain ? '${l.niveauIncertain} · ${a.libelle}' : niveauLibelle(l, a.niveau),
                    style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

/// Aucune alerte : conclusion seulement si tout a été vérifié.
class _Aucune extends StatelessWidget {
  const _Aucune(this.r, {required this.marque});

  final ResultatAnalyse r;
  final String Function(String) marque;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final a = theme.extension<AccentColors>()!;
    final complet = r.aucuneInteraction;
    return AvecPied(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 32, 24, 24),
        crossAxisAlignment: CrossAxisAlignment.center,
        pied: PiedSource(r),
        children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: complet ? a.vert : theme.colorScheme.secondaryContainer,
                child: Icon(complet ? Icons.check : Icons.help_outline,
                    size: 40, color: complet ? a.surAccent : theme.colorScheme.onSecondaryContainer),
              ),
            ),
            const SizedBox(height: 16),
            Text(complet ? l.aucuneInteraction : l.aucuneInteractionVerifies,
                textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (complet)
              Text(l.aucuneInteractionTexte,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant))
            else
              NoteNonVerifies(r, marques: marque),
        ]);
  }
}

/// Écran B : moins de deux médicaments.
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
              backgroundColor: a.bleu,
              child: Icon(Icons.hub_outlined, size: 52, color: a.surAccent),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.interactionsVideTitre, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.interactionsVideTexte,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Couleur principale : le texte blanc sur le bleu vif n'atteindrait que 3,9:1.
          FilledButton.icon(
            onPressed: onAjouter,
            icon: const Icon(Icons.add),
            label: Text(l.addMedicine),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            // Texte violet rapproché de la couleur du texte : contraste suffisant en clair comme en sombre.
            style: OutlinedButton.styleFrom(
                foregroundColor: Color.lerp(a.violet, theme.colorScheme.onSurface, 0.3),
                side: BorderSide(color: a.violet, width: 1.5)),
            onPressed: () => ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(l.comingSoon))),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l.photoBientot),
          ),
            ]),
          ),
        ]),
      ),
    );
  }
}
