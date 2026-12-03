import 'package:flutter/material.dart';

import '../../data/axone.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import 'fiche_vidal_screen.dart';

/// Axone : conversation avec un assistant dont les réponses viennent des seules fiches VIDAL des médicaments de
/// l'ordonnance et de ceux nommés dans la conversation. Chaque information renvoie au passage cité de la fiche.
/// Rien n'est enregistré : la conversation disparaît à la fermeture de l'app ou avec « Nouvelle conversation ».
class AxoneScreen extends StatefulWidget {
  const AxoneScreen({super.key});

  @override
  State<AxoneScreen> createState() => _AxoneScreenState();
}

class _AxoneScreenState extends State<AxoneScreen> {
  final _texte = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _texte.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<String> _ids(BuildContext context) => [for (final p in Services.of(context).ordonnance.produits) p.id];

  void _envoyer([String? texte]) {
    final services = Services.of(context);
    final q = (texte ?? _texte.text).trim();
    if (q.length < 2 || services.axone.enCours) return;
    _texte.clear();
    services.axone.envoyer(q, _ids(context));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final services = Services.of(context);
    final conv = services.axone;
    return ListenableBuilder(
      listenable: Listenable.merge([conv, services.ordonnance]),
      builder: (context, _) {
        final bulles = conv.bulles;
        final echec = conv.echec;
        final vide = bulles.isEmpty && !conv.enCours;
        // Liste inversée : la conversation reste collée au champ de saisie, la dernière bulle visible.
        final elements = <Widget>[
          if (echec != null)
            _Erreur(texte: apiFailureMessage(l, echec), onRetry: () => conv.reessayer(_ids(context))),
          if (conv.enCours) const _Reflexion(),
          for (final b in bulles.reversed)
            switch (b) {
              BullePharmacien(:final texte) => _BullePharmacien(texte),
              BulleAxone(:final r) => _BulleAxone(r),
            },
        ];
        return Scaffold(
          appBar: AppBar(
            title: Text(l.axoneTitle),
            actions: [
              if (bulles.isNotEmpty)
                IconButton(
                  tooltip: l.axoneNew,
                  onPressed: () {
                    conv.nouvelle();
                    _focus.requestFocus();
                  },
                  icon: const Icon(Icons.add_comment_outlined),
                ),
            ],
          ),
          body: Column(children: [
            _Perimetre(services.ordonnance.produits.map((p) => p.marque).toList()),
            Expanded(
              child: vide
                  ? _Accueil(onSuggestion: _envoyer)
                  : ListView(
                      reverse: true,
                      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
                      children: elements,
                    ),
            ),
            _Saisie(controller: _texte, focus: _focus, enCours: conv.enCours, onSend: _envoyer),
          ]),
        );
      },
    );
  }
}

/// Bandeau : sur quoi Axone s'appuie (l'ordonnance en cours ou les médicaments nommés).
class _Perimetre extends StatelessWidget {
  const _Perimetre(this.marques);

  final List<String> marques;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Material(
      color: s.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        child: Row(children: [
          ExcludeSemantics(child: Icon(Icons.description_outlined, size: 18, color: s.onSurfaceVariant)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(marques.isEmpty ? l.axoneScopeNone : l.axoneScopeOrdonnance(marques.join(', ')),
                style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant), maxLines: 2,
                overflow: TextOverflow.ellipsis),
          ),
        ]),
      ),
    );
  }
}

class _Accueil extends StatelessWidget {
  const _Accueil({required this.onSuggestion});

  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final suggestions = [l.axoneSuggestGrossesse, l.axoneSuggestPosologie, l.axoneSuggestEffets, l.axoneSuggestRein];
    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 28, 20, 16),
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: s.primaryContainer, shape: BoxShape.circle),
            child: ExcludeSemantics(child: Icon(Icons.forum_outlined, size: 32, color: s.onPrimaryContainer)),
          ),
        ),
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: Text(l.axoneHello, textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        Text(l.axoneIntro, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge!.copyWith(color: s.onSurfaceVariant)),
        const SizedBox(height: 22),
        Text(l.axoneSuggestions, style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final q in suggestions) ActionChip(label: Text(q), onPressed: () => onSuggestion(q)),
        ]),
      ],
    );
  }
}

class _BullePharmacien extends StatelessWidget {
  const _BullePharmacien(this.texte);

  final String texte;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Semantics(
      label: l.axoneYou,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.82),
          child: Container(
            margin: const EdgeInsetsDirectional.only(start: 40, bottom: 10),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: s.primary,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(18),
                topEnd: Radius.circular(18),
                bottomStart: Radius.circular(18),
                bottomEnd: Radius.circular(4),
              ),
            ),
            child: Text(texte, style: theme.textTheme.bodyLarge!.copyWith(color: s.onPrimary)),
          ),
        ),
      ),
    );
  }
}

/// Cadre commun des messages d'Axone (à gauche, avec son nom).
class _CadreAxone extends StatelessWidget {
  const _CadreAxone({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 12, end: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(color: s.primaryContainer, shape: BoxShape.circle),
            child: ExcludeSemantics(child: Icon(Icons.forum_outlined, size: 15, color: s.onPrimaryContainer)),
          ),
          const SizedBox(width: 8),
          Text(l.axoneTitle, style: theme.textTheme.labelLarge!.copyWith(fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: s.surfaceContainerLow,
            border: Border.all(color: s.outlineVariant),
            borderRadius: const BorderRadiusDirectional.only(
              topStart: Radius.circular(4),
              topEnd: Radius.circular(18),
              bottomStart: Radius.circular(18),
              bottomEnd: Radius.circular(18),
            ),
          ),
          child: child,
        ),
      ]),
    );
  }
}

class _BulleAxone extends StatelessWidget {
  const _BulleAxone(this.r);

  final ReponseAxone r;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final discret = theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant);
    final sansFiche = [for (final m in r.medicaments) if (!m.aUneFiche) m.nom];
    return _CadreAxone(
      // Réponse et extraits en français : de gauche à droite, même dans l'interface arabe.
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (r.reponse.isNotEmpty)
            for (final p in r.reponse)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 6),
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
              )
          else if (r.extraits.isNotEmpty) ...[
            Text(l.axoneExtractsOnly, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 10),
            for (final e in r.extraits)
              Padding(padding: const EdgeInsetsDirectional.only(bottom: 8), child: _CarteExtrait(e)),
          ] else
            Text(l.axoneNotFound, style: theme.textTheme.bodyLarge),
          if (sansFiche.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(l.axoneNoFiche(sansFiche.join(', ')), style: discret),
          ],
          if (r.reponse.any((p) => p.sources.isNotEmpty)) ...[
            const SizedBox(height: 6),
            Text(l.axoneCheck, style: discret),
          ],
          const SizedBox(height: 2),
          Text(r.source, style: discret),
        ]),
      ),
    );
  }
}

class _Reflexion extends StatelessWidget {
  const _Reflexion();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return _CadreAxone(
      child: Row(children: [
        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)),
        const SizedBox(width: 12),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text(l.axoneThinking,
                style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
        ),
      ]),
    );
  }
}

class _Erreur extends StatelessWidget {
  const _Erreur({required this.texte, required this.onRetry});

  final String texte;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return _CadreAxone(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Icon(Icons.cloud_off_outlined, color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(width: 10),
          Expanded(child: Text(texte, style: theme.textTheme.bodyLarge)),
        ]),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: Text(l.retry)),
      ]),
    );
  }
}

class _Saisie extends StatelessWidget {
  const _Saisie({required this.controller, required this.focus, required this.enCours, required this.onSend});

  final TextEditingController controller;
  final FocusNode focus;
  final bool enCours;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Material(
      color: s.surface,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focus,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: l.axoneHint,
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                tooltip: l.axoneSend,
                onPressed: enCours ? null : onSend,
                style: IconButton.styleFrom(
                  backgroundColor: s.primary,
                  foregroundColor: s.onPrimary,
                  disabledBackgroundColor: s.surfaceContainerHighest,
                  disabledForegroundColor: s.onSurfaceVariant,
                  minimumSize: const Size.square(52),
                ),
                icon: const Icon(Icons.send_rounded),
                iconSize: 24,
              ),
            ]),
            const SizedBox(height: 4),
            Text(l.axonePrivacy,
                textAlign: TextAlign.center, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}

void _ouvrir(BuildContext context, ExtraitVidal e) => ouvrirFicheVidal(context,
    groupe: e.groupe, marques: e.medicaments.join(', '), rubrique: e.rubrique, passage: e.texte);

/// Renvoi [n] vers un extrait : ouvre la fiche VIDAL au passage cité.
class _Renvoi extends StatelessWidget {
  const _Renvoi(this.i, this.e);

  final int i;
  final ExtraitVidal e;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return Semantics(
      link: true,
      label: l.axoneSourceLink(i + 1, e.medicaments.join(', '), e.rubriqueTitre),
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

/// Extrait VIDAL exact (quand Axone n'a pas pu rédiger) : ouvre la fiche au passage.
class _CarteExtrait extends StatelessWidget {
  const _CarteExtrait(this.e);

  final ExtraitVidal e;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final niveau = e.niveau;
    final sousTitres = e.contexte.split(' > ').skip(1).join(' › ');
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _ouvrir(context, e),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: e.medicaments.join(', '), style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: ' · ${e.rubriqueTitre}', style: TextStyle(color: s.primary, fontWeight: FontWeight.w700)),
                ]),
                style: theme.textTheme.titleSmall,
              ),
              if (niveau != null) PastilleNiveau(niveau),
            ]),
            if (sousTitres.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(sousTitres, style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
            ],
            const SizedBox(height: 6),
            Text(e.texte, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Text(e.citation, style: theme.textTheme.labelSmall!.copyWith(color: s.onSurfaceVariant))),
              const SizedBox(width: 8),
              Text(l.axoneOpenFiche, style: theme.textTheme.labelLarge!.copyWith(color: s.primary, fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right, size: 18, color: s.primary),
            ]),
          ]),
        ),
      ),
    );
  }
}
