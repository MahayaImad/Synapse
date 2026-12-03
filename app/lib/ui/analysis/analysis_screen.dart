import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../data/analyse.dart';
import '../../data/ordonnance.dart';
import '../../data/product.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../search/search_screen.dart';
import '../theme.dart';
import 'fiche_analyse.dart';
import 'interactions_tab.dart';
import 'niveaux.dart';
import 'question_screen.dart';

/// Onglet Analyse : ordonnance en cours (écrans 1 et 2), interactions, effets indésirables.
class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});

  @override
  State<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen> with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this);

  /// Niveau affiché seul dans la synthèse et le détail (en mémoire).
  final _filtre = ValueNotifier<Niveau?>(null);

  @override
  void dispose() {
    _filtre.dispose();
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _vider(Ordonnance o) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.clearOrdonnanceTitle),
        content: Text(l.clearOrdonnanceBody(o.produits.length)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.keep)),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(l.clear)),
        ],
      ),
    );
    if (ok == true) {
      o.vider();
      _tabs.index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final o = Services.of(context).ordonnance;
    return ListenableBuilder(
      listenable: o,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: Text(l.navAnalysis),
          actions: [
            if (o.produits.isNotEmpty)
              IconButton(
                  tooltip: l.questionAsk,
                  onPressed: () => ouvrirQuestion(context, o.produits),
                  icon: const Icon(Icons.question_answer_outlined)),
            if (o.produits.isNotEmpty)
              IconButton(tooltip: l.clearOrdonnance, onPressed: () => _vider(o), icon: const Icon(Icons.delete_outline)),
          ],
        ),
        body: Column(children: [
          Material(
            color: theme.colorScheme.surfaceContainerLowest,
            child: TabBar(
              controller: _tabs,
              // Texte agrandi : onglets défilants plutôt que coupés en plein mot.
              isScrollable: MediaQuery.textScalerOf(context).scale(14) > 18,
              tabAlignment: MediaQuery.textScalerOf(context).scale(14) > 18 ? TabAlignment.start : null,
              labelPadding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
              tabs: [
                _Onglet(l.tabOrdonnance, compteur: _compteurOrdonnance(context, o)),
                _Onglet(l.tabInteractions, compteur: _compteurInteractions(context, o.analyse)),
                _Onglet(l.tabEffets),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(controller: _tabs, children: [
              _OrdonnanceTab(o, filtre: _filtre, onVoirInteractions: () => _tabs.animateTo(1)),
              InteractionsTab(o,
                  filtre: _filtre,
                  onAjouter: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => const SearchScreen(addMode: true)))),
              _Bientot(icon: Icons.healing_outlined, message: l.effetsSoon),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _Compteur {
  const _Compteur(this.texte, this.semantique, this.fond, this.couleur);

  final String texte;
  final String semantique;
  final Color fond;
  final Color couleur;
}

_Compteur? _compteurOrdonnance(BuildContext context, Ordonnance o) {
  if (o.produits.isEmpty) return null;
  final s = Theme.of(context).colorScheme;
  final n = o.produits.length;
  return _Compteur('$n', AppLocalizations.of(context).medicamentsCount(n), s.secondaryContainer, s.onSecondaryContainer);
}

/// Nombre d'alertes, à la couleur de la plus grave ; gris si la plus grave est « incertain ».
_Compteur? _compteurInteractions(BuildContext context, EtatAnalyse etat) {
  if (etat is! AnalyseTerminee || etat.resultat.alertes.isEmpty) return null;
  final theme = Theme.of(context);
  final alertes = etat.resultat.alertes;
  final graves = [for (final a in alertes) a.gravite];
  final Gravite? pire = graves.contains(null) ? null : graves.reduce((a, b) => a!.index <= b!.index ? a : b);
  final ton = pire == null ? null : theme.extension<SeverityColors>()!.of(pire);
  return _Compteur('${alertes.length}', AppLocalizations.of(context).alertesCount(alertes.length),
      ton?.pastille ?? theme.colorScheme.onSurfaceVariant, ton?.surPastille ?? theme.colorScheme.surface);
}

class _Onglet extends StatelessWidget {
  const _Onglet(this.label, {this.compteur});

  final String label;
  final _Compteur? compteur;

  @override
  Widget build(BuildContext context) {
    final c = compteur;
    return Tab(
      height: 56,
      child: Semantics(
        label: c == null ? label : '$label, ${c.semantique}',
        excludeSemantics: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis)),
          if (c != null) ...[
            const SizedBox(width: 6),
            Container(
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: c.fond, borderRadius: BorderRadius.circular(12)),
              child: Text(c.texte,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      color: c.couleur, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ],
        ]),
      ),
    );
  }
}

class _OrdonnanceTab extends StatelessWidget {
  const _OrdonnanceTab(this.o, {required this.filtre, required this.onVoirInteractions});

  final Ordonnance o;
  final ValueNotifier<Niveau?> filtre;
  final VoidCallback onVoirInteractions;

  void _ajouter(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchScreen(addMode: true)));

  void _retirer(BuildContext context, Product p) {
    final l = AppLocalizations.of(context);
    final r = o.retirer(p.id);
    if (r == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l.removedFromAnalysis(p.marque)),
        action: SnackBarAction(label: l.undo, onPressed: () => o.annuler(r)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final produits = o.produits;
    if (produits.isEmpty) {
      return Column(children: [
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 32, vertical: 24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 44,
                    backgroundColor: theme.colorScheme.secondaryContainer,
                    child: Icon(Icons.description_outlined, size: 40, color: theme.colorScheme.onSecondaryContainer),
                  ),
                ),
                const SizedBox(height: 14),
                Text(l.ordonnanceEmpty, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(l.ordonnanceEmptyText,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ]),
            ),
          ),
        ),
        _Pied(children: [
          Text(l.addMedicine, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
          Row(children: [
            Expanded(child: _BoutonAjout(label: l.addMedicineHint, icon: Icons.search, onTap: () => _ajouter(context))),
            const SizedBox(width: 10),
            _BoutonPhoto(),
          ]),
          Text(l.photoSoonNote, style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ]),
      ]);
    }
    final etat = o.analyse;
    final resultat = etat is AnalyseTerminee ? etat.resultat : null;
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 16),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              runSpacing: 2,
              children: [
                Text(l.ordonnanceList, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                Text(l.swipeToRemove, style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 10),
            for (final p in produits)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 10),
                child: _CarteProduit(
                  p,
                  note: resultat == null ? null : noteProduit(l, resultat, p.id),
                  onRetirer: () => _retirer(context, p),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => FicheAnalyse(productId: p.id, filtre: filtre))),
                ),
              ),
            const SizedBox(height: 4),
            _TuileQuestion(onTap: () => ouvrirQuestion(context, produits)),
          ],
        ),
      ),
      _Pied(children: [
        _BoutonAjout(label: l.addMedicine, icon: Icons.add, onTap: () => _ajouter(context), accent: true),
        if (produits.length >= 2)
          FilledButton(onPressed: onVoirInteractions, child: Text(l.seeInteractions))
        else
          Text(l.addSecond, style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ]),
    ]);
  }
}

class _CarteProduit extends StatelessWidget {
  const _CarteProduit(this.p, {required this.note, required this.onRetirer, required this.onTap});

  final Product p;
  final String? note;
  final VoidCallback onRetirer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final dosage = p.dosage.isEmpty ? l.dosageUnknown : p.dosage;
    final radius = BorderRadius.circular(14);
    return Semantics(
      container: true,
      customSemanticsActions: {CustomSemanticsAction(label: l.removeFromAnalysis): onRetirer},
      child: ClipRRect(
        borderRadius: radius,
        child: Dismissible(
          key: ValueKey(p.id),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onRetirer(),
          background: Container(
            color: s.inverseSurface,
            alignment: AlignmentDirectional.centerEnd,
            padding: const EdgeInsetsDirectional.only(end: 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.delete_outline, color: s.onInverseSurface),
              const SizedBox(height: 4),
              Text(l.removeShort,
                  style: theme.textTheme.labelMedium!.copyWith(color: s.onInverseSurface, fontWeight: FontWeight.w800)),
            ]),
          ),
          child: Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(borderRadius: radius),
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 11, 12, 11),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.marque, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: noBreakAfterSlash('$dosage · ${p.forme} · ')),
                          TextSpan(text: p.dci, style: TextStyle(color: s.primary, fontWeight: FontWeight.w700)),
                        ]),
                        style: theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant),
                      ),
                      if (note case final n?)
                        Container(
                          margin: const EdgeInsetsDirectional.only(top: 6),
                          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: s.surfaceContainerLow,
                            border: Border.all(color: s.outlineVariant),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(n,
                              style: theme.textTheme.labelMedium!.copyWith(color: s.onSurface, fontWeight: FontWeight.w700)),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  Icon(Icons.chevron_right, color: s.onSurfaceVariant, size: 22),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void ouvrirQuestion(BuildContext context, List<Product> produits) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => QuestionScreen(produits: List.of(produits))));

/// Entrée vers la question sur les fiches VIDAL, sous la liste des médicaments.
class _TuileQuestion extends StatelessWidget {
  const _TuileQuestion({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: s.secondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
          child: Row(children: [
            ExcludeSemantics(child: Icon(Icons.question_answer_outlined, color: s.onSecondaryContainer)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.questionAsk,
                    style: theme.textTheme.titleMedium!.copyWith(color: s.onSecondaryContainer, fontWeight: FontWeight.w800)),
                Text(l.questionAskSub, style: theme.textTheme.bodyMedium!.copyWith(color: s.onSecondaryContainer)),
              ]),
            ),
            Icon(Icons.chevron_right, color: s.onSecondaryContainer),
          ]),
        ),
      ),
    );
  }
}

class _Pied extends StatelessWidget {
  const _Pied({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: s.surfaceContainerLowest, border: Border(top: BorderSide(color: s.outlineVariant))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 10), c],
          ]),
        ),
      ),
    );
  }
}

/// Bouton en forme de champ : ouvre la recherche pour ajouter un médicament.
class _BoutonAjout extends StatelessWidget {
  const _BoutonAjout({required this.label, required this.icon, required this.onTap, this.accent = false});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final field = theme.extension<FieldColors>()!;
    return Semantics(
      button: true,
      child: Material(
        color: field.fill,
        shape: StadiumBorder(side: BorderSide(color: field.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
              child: Row(children: [
                Icon(icon, color: s.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(label,
                      maxLines: accent ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge!.copyWith(
                          color: accent ? s.primary : s.onSurfaceVariant, fontWeight: accent ? FontWeight.w700 : null)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoutonPhoto extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final a = Theme.of(context).extension<AccentColors>()!;
    return IconButton.filled(
      tooltip: l.photoSoon,
      style: IconButton.styleFrom(
          backgroundColor: a.violet, foregroundColor: a.surAccent, minimumSize: const Size.square(52)),
      onPressed: () => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.comingSoon))),
      icon: const Icon(Icons.photo_camera_outlined),
    );
  }
}

class _Bientot extends StatelessWidget {
  const _Bientot({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: theme.colorScheme.secondaryContainer,
              child: Icon(icon, size: 36, color: theme.colorScheme.onSecondaryContainer),
            ),
          ),
          const SizedBox(height: 16),
          Text(l.comingSoon, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ]),
      ),
    );
  }
}
