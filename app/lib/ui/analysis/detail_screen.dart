import 'package:flutter/material.dart';

import '../../data/analyse.dart';
import '../../data/ordonnance.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'fiche_analyse.dart';
import 'interactions_tab.dart';
import 'niveaux.dart';

/// Écran 5 : alertes groupées par niveau (du plus grave au moins grave), filtre partagé avec la synthèse.
class DetailInteractions extends StatelessWidget {
  const DetailInteractions(this.o, {super.key, required this.filtre});

  final Ordonnance o;
  final ValueNotifier<Niveau?> filtre;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([o, filtre]),
      builder: (context, _) {
        final etat = o.analyse;
        if (etat is! AnalyseTerminee) {
          // L'ordonnance a changé : nouvelle analyse en cours ou en échec, la synthèse l'affiche.
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Padding(
                padding: const EdgeInsetsDirectional.all(32),
                child: Text(l.analyseIndisponible, textAlign: TextAlign.center),
              ),
            ),
          );
        }
        final r = etat.resultat;
        final f = filtreEffectif(r, filtre.value);
        final alertes = alertesFiltrees(r, filtre.value);
        return Scaffold(
          appBar: AppBar(title: Text(l.alertesTitre(alertes.length))),
          body: AvecPied(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
              pied: PiedSource(r),
              children: [
                _Filtre(f),
                for (final n in Niveau.values)
                  if (alertes.where((a) => a.niveau == n).toList() case final groupe when groupe.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      header: true,
                      child: Text(groupeTitre(l, n, groupe.length),
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall!
                              .copyWith(color: niveauTon(context, n).texte, fontWeight: FontWeight.w800)),
                    ),
                    for (final a in groupe) ...[const SizedBox(height: 8), _CarteAlerte(a, o, filtre)],
                  ],
                if (NoteNonVerifies.utile(r)) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(l.nonVerifies(r.nonVerifiables.length + r.inconnus.length),
                        style: Theme.of(context).textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 8),
                  NoteNonVerifies(r, marques: (id) => marqueDe(o, id)),
                ],
              ]),
        );
      },
    );
  }
}

/// « Niveaux affichés : Tous · modifier » ; revient à la synthèse où se trouvent les filtres.
class _Filtre extends StatelessWidget {
  const _Filtre(this.f);

  final Niveau? f;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
      Text(l.niveauxAffiches, style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant)),
      ActionChip(
        avatar: const Icon(Icons.tune, size: 18),
        label: Text(f == null ? l.tousModifier : l.niveauModifier(niveauLibelle(l, f!))),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    ]);
  }
}

class _CarteAlerte extends StatefulWidget {
  const _CarteAlerte(this.a, this.o, this.filtre);

  final Alerte a;
  final Ordonnance o;
  final ValueNotifier<Niveau?> filtre;

  @override
  State<_CarteAlerte> createState() => _CarteAlerteState();
}

class _CarteAlerteState extends State<_CarteAlerte> {
  bool _ouvert = false;

  void _fiche(String id) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FicheAnalyse(productId: id, filtre: widget.filtre)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final a = widget.a;
    final ton = niveauTon(context, a.niveau);
    final corps = theme.textTheme.bodyMedium!.copyWith(color: s.onSurface, height: 1.45);
    final texte = TextSpan(children: [
      TextSpan(text: l.risque, style: const TextStyle(fontWeight: FontWeight.w800)),
      TextSpan(text: ' · ${a.risque}'),
      if (a.conduite.isNotEmpty) ...[
        TextSpan(text: '\n${l.conduite}', style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: ' · ${a.conduite}'),
      ],
    ], style: corps);
    final lien = theme.textTheme.titleMedium!.copyWith(
        color: ton.texte, fontWeight: FontWeight.w800, decoration: TextDecoration.underline, decorationColor: ton.texte);
    Widget produit(ProduitRef p) => Tooltip(
          message: l.ficheDe(p.marque),
          child: InkWell(
            onTap: () => _fiche(p.id),
            // Cible ≥ 48 dp : le lien porte toute la hauteur du bandeau.
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: Text(marqueDe(widget.o, p.id, p.marque), style: lien),
                ),
              ),
            ),
          ),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          container: true,
          label: coupleDe(l, widget.o, a),
          explicitChildNodes: true,
          child: Container(
            color: ton.fond,
            padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 0),
            child: Row(children: [
              PastilleNiveau(a.niveau),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  produit(a.produitA),
                  ExcludeSemantics(child: Text('  ×  ', style: lien.copyWith(decoration: TextDecoration.none))),
                  produit(a.produitB),
                ]),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 14, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (a.niveau == Niveau.incertain) ...[
              Text('${l.niveauIncertain} · ${a.libelle}',
                  style: theme.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
            ],
            Text(a.classes.join(' / '),
                style: theme.textTheme.labelMedium!.copyWith(color: s.primary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            LayoutBuilder(builder: (context, c) {
              final mesure = TextPainter(
                text: texte,
                maxLines: 3,
                textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context),
              )..layout(maxWidth: c.maxWidth);
              final long = mesure.didExceedMaxLines;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(texte, maxLines: _ouvert || !long ? null : 3, overflow: _ouvert || !long ? null : TextOverflow.ellipsis),
                if (long)
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 40)),
                    onPressed: () => setState(() => _ouvert = !_ouvert),
                    child: Text(_ouvert ? l.reduire : l.lireSuite),
                  ),
              ]);
            }),
            if (a.liaisonAVerifier) ...[
              const SizedBox(height: 6),
              _Mention(l.liaisonAVerifier),
            ],
            const SizedBox(height: 4),
            Text(a.source, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
            _PrisEnCompte(a, widget.o),
          ]),
        ),
      ]),
    );
  }
}

class _Mention extends StatelessWidget {
  const _Mention(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final w = theme.extension<StatusColors>()!;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: w.warningContainer, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.help_outline, size: 16, color: w.onWarningContainer),
        const SizedBox(width: 6),
        Flexible(
          child: Text(texte,
              style: theme.textTheme.labelMedium!.copyWith(color: w.onWarningContainer, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// Case « J'ai pris en compte » : en mémoire seulement, jamais enregistrée.
class _PrisEnCompte extends StatelessWidget {
  const _PrisEnCompte(this.a, this.o);

  final Alerte a;
  final Ordonnance o;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final vu = o.estPrisEnCompte(a);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: MergeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => o.basculerPrisEnCompte(a),
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Checkbox(value: vu, onChanged: (_) => o.basculerPrisEnCompte(a)),
              Text(l.prisEnCompte, style: theme.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
  }
}
