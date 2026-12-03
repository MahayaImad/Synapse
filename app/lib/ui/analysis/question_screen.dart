import 'package:flutter/material.dart';

import '../../data/api_client.dart';
import '../../data/product.dart';
import '../../data/question.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import '../theme.dart';

sealed class _Etat {
  const _Etat();
}

class _Attente extends _Etat {
  const _Attente();
}

class _EnCours extends _Etat {
  const _EnCours();
}

class _Reponse extends _Etat {
  const _Reponse(this.r);

  final ReponseQuestion r;
}

class _Echec extends _Etat {
  const _Echec(this.f);

  final ApiFailure f;
}

/// Question du pharmacien sur les fiches VIDAL des produits de l'ordonnance.
/// Réponse = passages VIDAL exacts et cités ; rien n'est enregistré (ni question, ni réponse).
class QuestionScreen extends StatefulWidget {
  const QuestionScreen({super.key, required this.produits});

  final List<Product> produits;

  @override
  State<QuestionScreen> createState() => _QuestionScreenState();
}

class _QuestionScreenState extends State<QuestionScreen> {
  final _texte = TextEditingController();
  final _focus = FocusNode();
  _Etat _etat = const _Attente();
  int _demande = 0;
  bool _tropCourte = false;

  @override
  void initState() {
    super.initState();
    _texte.addListener(() {
      if (_tropCourte && _texte.text.trim().length >= 3) setState(() => _tropCourte = false);
    });
  }

  @override
  void dispose() {
    _texte.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _chercher() async {
    if (_etat is _EnCours) return;
    if (_texte.text.trim().length < 3) {
      setState(() => _tropCourte = true);
      _focus.requestFocus();
      return;
    }
    _focus.unfocus();
    final api = Services.of(context).apiClient;
    final n = ++_demande;
    setState(() => _etat = const _EnCours());
    _Etat etat;
    try {
      etat = _Reponse(await api.question([for (final p in widget.produits) p.id], _texte.text));
    } on ApiException catch (e) {
      etat = _Echec(e.failure);
    }
    if (!mounted || n != _demande) return;
    setState(() => _etat = etat);
  }

  void _suggestion(String q) {
    _texte.text = q;
    _chercher();
  }

  String _marques(Iterable<String> ids) {
    final par = {for (final p in widget.produits) p.id: p.marque};
    return ids.map((id) => par[id] ?? id).join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final discret = theme.textTheme.bodyMedium!.copyWith(color: s.onSurfaceVariant);
    final etat = _etat;
    return Scaffold(
      appBar: AppBar(title: Text(l.questionTitle)),
      body: ListView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
        children: [
          Text(l.questionScope(_marques(widget.produits.map((p) => p.id))), style: discret),
          const SizedBox(height: 14),
          TextField(
            controller: _texte,
            focusNode: _focus,
            autofocus: true,
            minLines: 1,
            maxLines: 4,
            maxLength: 500,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _chercher(),
            decoration: InputDecoration(
              labelText: l.questionLabel,
              hintText: l.questionHint,
              helperText: l.questionPrivacy,
              helperMaxLines: 3,
              errorText: _tropCourte ? l.questionTooShort : null,
              prefixIcon: const Icon(Icons.help_outline),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _chercher,
            icon: const Icon(Icons.search),
            label: Text(l.questionSearch),
          ),
          const SizedBox(height: 18),
          switch (etat) {
            _Attente() => _Suggestions(onTap: _suggestion),
            _EnCours() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const LinearProgressIndicator(),
                const SizedBox(height: 10),
                Semantics(liveRegion: true, child: Text(l.questionSearching, style: discret)),
              ]),
            _Echec(:final f) => _Message(
                icon: Icons.cloud_off_outlined,
                titre: apiFailureMessage(l, f),
                action: FilledButton.tonalIcon(onPressed: _chercher, icon: const Icon(Icons.refresh), label: Text(l.retry)),
              ),
            _Reponse(:final r) => _Resultats(r, marques: _marques),
          },
        ],
      ),
    );
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.onTap});

  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final questions = [l.questionSuggestGrossesse, l.questionSuggestEffets, l.questionSuggestRein, l.questionSuggestAlcool];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(l.questionSuggestions, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final q in questions) ActionChip(label: Text(q), onPressed: () => onTap(q)),
      ]),
    ]);
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.titre, this.texte, this.action});

  final IconData icon;
  final String titre;
  final String? texte;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      color: s.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            ExcludeSemantics(child: Icon(icon, color: s.onSurfaceVariant)),
            const SizedBox(width: 10),
            Expanded(child: Text(titre, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800))),
          ]),
          if (texte case final t?) ...[
            const SizedBox(height: 8),
            Text(t, style: theme.textTheme.bodyLarge),
          ],
          if (action case final a?) ...[const SizedBox(height: 12), a],
        ]),
      ),
    );
  }
}

class _Resultats extends StatelessWidget {
  const _Resultats(this.r, {required this.marques});

  final ReponseQuestion r;
  final String Function(Iterable<String>) marques;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final discret = theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (r.incertain)
        _Message(icon: Icons.help_outline, titre: l.questionUncertainTitle, texte: l.questionUncertainText)
      else ...[
        Semantics(
          header: true,
          child: Text(l.questionResults(r.extraits.length),
              style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 2),
        Text(r.parClaude ? l.questionChosenByAi : l.questionExact, style: discret),
        const SizedBox(height: 10),
        if (r.synthese case final t?)
          Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: _Synthese(t, source: r.source)),
        for (final e in r.extraits) Padding(padding: const EdgeInsetsDirectional.only(bottom: 10), child: _CarteExtrait(e)),
      ],
      const SizedBox(height: 6),
      if (!r.hybride) _Note(l.questionKeywordsOnly),
      if (r.sansFiche.isNotEmpty) _Note(l.questionNoFiche(marques(r.sansFiche))),
      if (r.inconnus.isNotEmpty) _Note(l.questionUnknown(marques(r.inconnus))),
      const SizedBox(height: 8),
      Text(r.source, style: discret, textDirection: TextDirection.ltr),
      const SizedBox(height: 4),
      Text(r.avertissement, style: discret.copyWith(fontWeight: FontWeight.w700)),
    ]);
  }
}

/// Phrase de liaison rédigée par l'IA : présentée comme telle, citée (licence VIDAL), jamais à la place des extraits.
class _Synthese extends StatelessWidget {
  const _Synthese(this.texte, {required this.source});

  final String texte;
  final String source;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final discret = theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant);
    return Container(
      decoration: BoxDecoration(
        color: s.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: BorderDirectional(start: BorderSide(color: s.outline, width: 4)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          ExcludeSemantics(child: Icon(Icons.auto_awesome_outlined, size: 18, color: s.onSurfaceVariant)),
          const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(l.questionSummaryTitle, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
        const SizedBox(height: 6),
        Text(texte, style: theme.textTheme.bodyLarge, textDirection: TextDirection.ltr),   // toujours en français
        const SizedBox(height: 6),
        Text(l.questionSummaryBy, style: discret),
        Text(source, style: discret, textDirection: TextDirection.ltr),
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ExcludeSemantics(child: Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(width: 8),
        Expanded(child: Text(texte, style: theme.textTheme.bodyMedium)),
      ]),
    );
  }
}

/// Niveaux de risque VIDAL (X critique … I bas) aux couleurs des gravités d'interaction.
Gravite? _ton(NiveauRisque n) => switch (n) {
      NiveauRisque.x => Gravite.ci,
      NiveauRisque.iii => Gravite.ad,
      NiveauRisque.ii => Gravite.pe,
      NiveauRisque.i => Gravite.apc,
      NiveauRisque.incertain => null,
    };

class _CarteExtrait extends StatelessWidget {
  const _CarteExtrait(this.e);

  final Extrait e;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final niveau = e.niveau;
    final g = niveau == null ? null : _ton(niveau);
    final ton = g == null ? null : theme.extension<SeverityColors>()!.of(g);
    final sousTitres = e.contexte.split(' > ').skip(1).join(' › ');
    // Texte agrandi : le niveau passe sous le titre plutôt que de couper la rubrique en plein mot.
    final grand = MediaQuery.textScalerOf(context).scale(14) > 21;
    final titre = Text.rich(
      TextSpan(children: [
        TextSpan(text: e.produits.map((p) => p.marque).join(', '), style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: ' · ${e.rubriqueTitre}', style: TextStyle(color: s.primary, fontWeight: FontWeight.w700)),
      ]),
      style: theme.textTheme.titleSmall,
    );
    final pastille = niveau == null
        ? null
        : Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: ton?.pastille ?? s.onSurfaceVariant, borderRadius: BorderRadius.circular(10)),
            child: Text(l.niveauRisque(niveau.libelle),
                style: theme.textTheme.labelMedium!.copyWith(color: ton?.surPastille ?? s.surface, fontWeight: FontWeight.w800)),
          );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        // Contenu VIDAL en français : toujours de gauche à droite, même dans l'interface arabe.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (grand || pastille == null) ...[
              titre,
              if (pastille != null) ...[const SizedBox(height: 6), pastille],
            ] else
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: titre),
                const SizedBox(width: 8),
                pastille,
              ]),
            if (sousTitres.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(sousTitres, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
            ],
            const SizedBox(height: 8),
            Text(e.texte, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(e.citation, style: theme.textTheme.labelSmall!.copyWith(color: s.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}
