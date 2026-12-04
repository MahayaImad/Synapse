import 'package:flutter/material.dart';

import '../../data/effets.dart';
import '../../data/ordonnance.dart';
import '../../l10n/app_localizations.dart';
import '../api_messages.dart';
import '../theme.dart';
import 'interactions_tab.dart' show marqueDe;
import 'niveaux.dart' show AvecPied;

/// Onglet Effets indésirables (maquettes D et D2) : effets VIDAL (RCP) des médicaments de l'ordonnance, par appareil.
/// Données VIDAL telles quelles : aucun LLM, aucune fréquence inventée ; une fréquence absente est « non précisée ».
class EffetsTab extends StatelessWidget {
  const EffetsTab(this.o, {super.key, required this.onAjouter});

  final Ordonnance o;
  final VoidCallback onAjouter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    if (o.produits.isEmpty) return _Vide(onAjouter: onAjouter);
    final etat = o.effets;
    // Onglet affiché : les effets sont chargés maintenant, puis tenus à jour à chaque changement de l'ordonnance.
    if (etat is EffetsAttente) WidgetsBinding.instance.addPostFrameCallback((_) => o.suivreEffets());
    return switch (etat) {
      EffetsAttente() || EffetsEnCours() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l.effetsChargement, style: theme.textTheme.bodyLarge),
          ]),
        ),
      EffetsEchec(:final echec) => Center(
          child: SingleChildScrollView(
            padding: const EdgeInsetsDirectional.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.cloud_off_outlined, size: 48, color: theme.colorScheme.error),
              const SizedBox(height: 12),
              Text(apiFailureMessage(l, echec), textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: o.rechargerEffets, icon: const Icon(Icons.refresh), label: Text(l.retry)),
            ]),
          ),
        ),
      EffetsTermines(:final resultat) => _Synthese(o, resultat),
    };
  }
}

enum _Tri { nombre, nom }

/// Libellé d'une fréquence ou du filtre « non précisée ».
String libelleFrequence(AppLocalizations l, ResultatEffets r, int? f) =>
    (f == null || f == FiltreFrequence.nonPrecisee) ? l.effetsNonPrecisee : (r.libelleFrequence(f) ?? l.effetsNonPrecisee);

/// Couleur d'accent d'un appareil, stable d'un tri à l'autre (catégorie, jamais un niveau de risque).
Color couleurAppareil(BuildContext context, Appareil a) {
  final id = a.id;
  if (id == null) return Theme.of(context).colorScheme.onSurfaceVariant;
  final tous = Theme.of(context).extension<AccentColors>()!.tous;
  return tous[id % tous.length];
}

class _Synthese extends StatefulWidget {
  const _Synthese(this.o, this.r);

  final Ordonnance o;
  final ResultatEffets r;

  @override
  State<_Synthese> createState() => _SyntheseState();
}

class _SyntheseState extends State<_Synthese> {
  String? _produit;
  final _frequences = <int>{};
  var _tri = _Tri.nombre;
  var _communsOuverts = false;

  static const _communsVisibles = 3;

  ResultatEffets get r => widget.r;

  String _marque(String id) =>
      marqueDe(widget.o, id, r.produits.where((p) => p.id == id).map((p) => p.marque).firstOrNull);

  void _ouvrir(Appareil a, String? produit) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => EffetsAppareilScreen(appareil: a, resultat: r, marque: _marque, unSeulProduit: produit != null)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final avecEffets = [for (final p in r.produits) if (!p.sansDonnees) p];
    // Médicament retiré de l'ordonnance entre-temps : retour à toute l'ordonnance.
    final produit = avecEffets.any((p) => p.id == _produit) ? _produit : null;
    final portee = r.vue(produit: produit);
    final filtre = _frequences.intersection(portee.frequencesPresentes.toSet());
    final vue = filtre.isEmpty ? portee : r.vue(produit: produit, frequences: filtre);
    final appareils = _tri == _Tri.nombre ? vue.parNombre : vue.parNom;
    final maxi = appareils.fold(0, (m, a) => a.effets.length > m ? a.effets.length : m);
    final communs = produit == null ? vue.communs : const <Effet>[];

    final notes = <Widget>[
      if (r.inconnus.isNotEmpty) _Note(l.effetsInconnus(r.inconnus.length)),
      for (final p in r.produits)
        if (p.sansDonnees)
          _Note(l.effetsSansDonnees(_marque(p.id)))
        else if (p.liaisonAVerifier)
          _Note(l.effetsLiaison(_marque(p.id))),
    ];

    return AvecPied(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 16),
      pied: _Pied(r),
      children: [
        if (notes.isNotEmpty) ...[...notes, const SizedBox(height: 8)],
        if (avecEffets.length > 1) ...[
          DropdownButtonFormField<String?>(
            key: ValueKey(produit),
            initialValue: produit,
            isExpanded: true,
            decoration: InputDecoration(labelText: l.effetsPortee, border: const OutlineInputBorder()),
            items: [
              DropdownMenuItem(value: null, child: Text(l.effetsTouteOrdonnance, overflow: TextOverflow.ellipsis)),
              for (final p in avecEffets)
                DropdownMenuItem(value: p.id, child: Text(_marque(p.id), overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _produit = v),
          ),
          const SizedBox(height: 12),
        ],
        if (portee.frequencesPresentes.length > 1) ...[
          Semantics(
            container: true,
            label: l.effetsFiltreFrequence,
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in portee.frequencesPresentes)
                FilterChip(
                  label: Text(libelleFrequence(l, r, f)),
                  selected: filtre.contains(f),
                  onSelected: (on) => setState(() => on ? _frequences.add(f) : _frequences.remove(f)),
                ),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        if (communs.isNotEmpty) ...[
          _Communs(
            communs: _communsOuverts ? communs : communs.take(_communsVisibles).toList(),
            total: communs.length,
            marque: _marque,
            onTous: communs.length > _communsVisibles && !_communsOuverts
                ? () => setState(() => _communsOuverts = true)
                : null,
          ),
          const SizedBox(height: 16),
        ],
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text('${l.effetsParAppareil} · ${l.effetsTotal(vue.total)}', style: theme.textTheme.titleMedium),
            ),
            Semantics(
              label: l.effetsTri,
              child: SegmentedButton<_Tri>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: _Tri.nombre, label: Text(l.effetsTriNombre)),
                  ButtonSegment(value: _Tri.nom, label: Text(l.effetsTriNom)),
                ],
                selected: {_tri},
                onSelectionChanged: (v) => setState(() => _tri = v.single),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (appareils.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 24),
            child: Column(children: [
              Text(l.effetsAucunFiltre, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              if (filtre.isNotEmpty)
                TextButton(onPressed: () => setState(_frequences.clear), child: Text(l.effetsEffacerFiltre)),
            ]),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            color: s.surfaceContainerLowest,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12), side: BorderSide(color: s.outlineVariant)),
            child: Column(children: [
              for (final (i, a) in appareils.indexed) ...[
                if (i > 0) Divider(height: 1, color: s.outlineVariant),
                _LigneAppareil(a, maxi: maxi, onTap: () => _ouvrir(a, produit)),
              ],
            ]),
          ),
      ],
    );
  }
}

class _LigneAppareil extends StatelessWidget {
  const _LigneAppareil(this.a, {required this.maxi, required this.onTap});

  final Appareil a;
  final int maxi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final n = a.effets.length;
    return Semantics(
      button: true,
      label: '${a.nom}, ${l.effetsCount(n)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(a.nom, style: theme.textTheme.bodyLarge)),
                  const SizedBox(width: 8),
                  Text('$n', style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: maxi == 0 ? 0 : n / maxi,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: couleurAppareil(context, a),
                  backgroundColor: s.surfaceContainerHigh,
                ),
              ]),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: s.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

class _Communs extends StatelessWidget {
  const _Communs({required this.communs, required this.total, required this.marque, required this.onTous});

  final List<Effet> communs;
  final int total;
  final String Function(String id) marque;
  final VoidCallback? onTous;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Semantics(
            header: true,
            child: Text('${l.effetsCommuns} · $total', style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 6),
          for (final e in communs)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: MergeSemantics(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    margin: const EdgeInsetsDirectional.only(top: 1, end: 10),
                    constraints: const BoxConstraints(minWidth: 26),
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: s.onSecondaryContainer, borderRadius: BorderRadius.circular(10)),
                    child: Text('${e.produits.length}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium!.copyWith(color: s.secondaryContainer, fontWeight: FontWeight.w800)),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(e.nom, style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                      Text(e.produits.map((c) => marque(c.id)).join(' · '),
                          style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
            ),
          if (onTous case final f?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: f, child: Text(l.effetsCommunsTous(total))),
            ),
        ]),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 2, end: 8),
          child: Icon(Icons.info_outline, size: 18, color: c),
        ),
        Expanded(child: Text(texte, style: theme.textTheme.bodyMedium!.copyWith(color: c))),
      ]),
    );
  }
}

class _Pied extends StatelessWidget {
  const _Pied(this.r);

  final ResultatEffets r;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: s.surfaceContainerLowest, border: Border(top: BorderSide(color: s.outlineVariant))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 12),
          child: Text('${r.source} · ${l.effetsSourceRcp} · ${r.avertissement}',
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
              backgroundColor: a.turquoise,
              child: Icon(Icons.healing_outlined, size: 52, color: a.surAccent),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.effetsVideTitre, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(l.effetsVideTexte,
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

/// Écran D2 : effets d'un appareil, de la plus fréquente à la moins fréquente, avec les médicaments qui les citent.
class EffetsAppareilScreen extends StatelessWidget {
  const EffetsAppareilScreen(
      {super.key, required this.appareil, required this.resultat, required this.marque, required this.unSeulProduit});

  final Appareil appareil;
  final ResultatEffets resultat;
  final String Function(String id) marque;

  /// Portée réduite à un médicament : sa fréquence seule, sans répéter son nom.
  final bool unSeulProduit;

  int _rang(Effet e) {
    var best = 1 << 30;
    for (final c in e.produits) {
      for (final f in resultat.frequences) {
        if (f.id == c.frequence && f.rang < best) best = f.rang;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final effets = [...appareil.effets]..sort((a, b) {
        final n = _rang(a).compareTo(_rang(b));
        return n != 0 ? n : cleTri(a.nom).compareTo(cleTri(b.nom));
      });
    return Scaffold(
      appBar: AppBar(title: Text(l.effetsAppareilTitre(appareil.nom, effets.length))),
      body: AvecPied(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 4, 0, 16),
        pied: _Pied(resultat),
        children: [
          for (final (i, e) in effets.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: s.outlineVariant),
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.nom, style: theme.textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  for (final c in e.produits)
                    Text(
                      unSeulProduit
                          ? libelleFrequence(l, resultat, c.frequence)
                          : l.effetsCitation(marque(c.id), libelleFrequence(l, resultat, c.frequence)),
                      style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant),
                    ),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
