import 'package:flutter/material.dart';

import '../../data/api_client.dart';
import '../../data/product.dart';
import '../../data/question.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import 'fiche_vidal_screen.dart';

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
        if (r.reponse.isNotEmpty) ...[
          _ReponseRedigee(r),
          const SizedBox(height: 18),
        ],
        Semantics(
          header: true,
          child: Text(r.reponse.isNotEmpty ? l.questionReferences : l.questionResults(r.extraits.length),
              style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 2),
        Text(r.parClaude ? l.questionChosenByAi : l.questionExact, style: discret),
        const SizedBox(height: 10),
        for (final (i, e) in r.extraits.indexed)
          Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 10),
              child: _CarteExtrait(e, numero: r.reponse.isNotEmpty ? i + 1 : null)),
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

/// Ouvre la fiche VIDAL de l'extrait, sur le passage cité.
void _ouvrir(BuildContext context, Extrait e) => ouvrirFicheVidal(context,
    groupe: e.groupe, marques: e.produits.map((p) => p.marque).join(', '), rubrique: e.rubrique, passage: e.texte);

/// Réponse rédigée par l'IA : chaque phrase suivie de ses renvois [n], qui ouvrent la fiche au passage cité.
class _ReponseRedigee extends StatelessWidget {
  const _ReponseRedigee(this.r);

  final ReponseQuestion r;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final discret = theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant);
    return Card(
      margin: EdgeInsets.zero,
      color: s.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 14),
        // Réponse en français, comme les extraits : de gauche à droite.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              ExcludeSemantics(child: Icon(Icons.auto_awesome_outlined, size: 20, color: s.primary)),
              const SizedBox(width: 8),
              Semantics(
                header: true,
                child: Text(l.questionAnswerTitle, style: theme.textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
              ),
            ]),
            const SizedBox(height: 8),
            for (final p in r.reponse)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 8),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: p.texte),
                    for (final i in p.sources) ...[
                      const TextSpan(text: ' '),
                      WidgetSpan(alignment: PlaceholderAlignment.middle, child: _Renvoi(i, r.extraits[i])),
                    ],
                  ]),
                  style: theme.textTheme.bodyLarge!.copyWith(height: 1.45),
                ),
              ),
            Text(l.questionAnswerBy, style: discret),
            Text(r.source, style: discret),
          ]),
        ),
      ),
    );
  }
}

/// Renvoi [n] vers un extrait : ouvre la fiche VIDAL au passage cité.
class _Renvoi extends StatelessWidget {
  const _Renvoi(this.i, this.e);

  final int i;
  final Extrait e;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Semantics(
      link: true,
      label: l.questionSourceLink(i + 1, e.produits.map((p) => p.marque).join(', '), e.rubriqueTitre),
      excludeSemantics: true,
      child: InkWell(
        onTap: () => _ouvrir(context, e),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 30, minHeight: 26),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
          decoration: BoxDecoration(color: s.primaryContainer, borderRadius: BorderRadius.circular(8)),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text('${i + 1}',
                style: theme.textTheme.labelLarge!.copyWith(color: s.onPrimaryContainer, fontWeight: FontWeight.w800)),
          ),
        ),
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

class _CarteExtrait extends StatelessWidget {
  const _CarteExtrait(this.e, {this.numero});

  final Extrait e;

  /// Numéro de renvoi dans la réponse rédigée (absent sans réponse).
  final int? numero;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final niveau = e.niveau;
    final sousTitres = e.contexte.split(' > ').skip(1).join(' › ');
    // Texte agrandi : le niveau passe sous le titre plutôt que de couper la rubrique en plein mot.
    final grand = MediaQuery.textScalerOf(context).scale(14) > 21;
    final titre = Text.rich(
      TextSpan(children: [
        if (numero case final n?)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: s.primaryContainer, borderRadius: BorderRadius.circular(6)),
                child: Text('$n',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium!.copyWith(color: s.onPrimaryContainer, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        TextSpan(text: e.produits.map((p) => p.marque).join(', '), style: const TextStyle(fontWeight: FontWeight.w800)),
        TextSpan(text: ' · ${e.rubriqueTitre}', style: TextStyle(color: s.primary, fontWeight: FontWeight.w700)),
      ]),
      style: theme.textTheme.titleSmall,
    );
    final pastille = niveau == null ? null : PastilleNiveau(niveau);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _ouvrir(context, e),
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
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(e.citation, style: theme.textTheme.labelSmall!.copyWith(color: s.onSurfaceVariant))),
              const SizedBox(width: 8),
              Text(l.questionOpenFiche, style: theme.textTheme.labelLarge!.copyWith(color: s.primary, fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right, size: 18, color: s.primary),
            ]),
          ]),
        ),
        ),
      ),
    );
  }
}
