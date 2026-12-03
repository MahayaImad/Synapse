import 'package:flutter/material.dart';

import '../../data/api_client.dart';
import '../../data/fiche_vidal.dart';
import '../../data/question.dart' show NiveauRisque;
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../api_messages.dart';
import '../theme.dart';

/// Niveaux de risque VIDAL (X critique … I bas) aux couleurs des gravités d'interaction.
Gravite? _ton(NiveauRisque n) => switch (n) {
      NiveauRisque.x => Gravite.ci,
      NiveauRisque.iii => Gravite.ad,
      NiveauRisque.ii => Gravite.pe,
      NiveauRisque.i => Gravite.apc,
      NiveauRisque.incertain => null,
    };

/// Pastille « Niveau III » aux couleurs de gravité de l'app.
class PastilleNiveau extends StatelessWidget {
  const PastilleNiveau(this.niveau, {super.key});

  final NiveauRisque niveau;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final g = _ton(niveau);
    final ton = g == null ? null : theme.extension<SeverityColors>()!.of(g);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: ton?.pastille ?? s.onSurfaceVariant, borderRadius: BorderRadius.circular(10)),
      child: Text(l.niveauRisque(niveau.libelle),
          style: theme.textTheme.labelMedium!.copyWith(color: ton?.surPastille ?? s.surface, fontWeight: FontWeight.w800)),
    );
  }
}

/// Ouvre la fiche VIDAL d'un groupe sur le passage cité (rubrique + texte exact).
Future<void> ouvrirFicheVidal(BuildContext context,
    {required int groupe, required String marques, String? rubrique, String? passage}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => FicheVidalScreen(groupe: groupe, marques: marques, rubrique: rubrique, passage: passage)));
}

/// Fiche VIDAL complète, texte exact, citée ; le passage cité par la réponse est surligné et mis en vue.
class FicheVidalScreen extends StatefulWidget {
  const FicheVidalScreen({super.key, required this.groupe, required this.marques, this.rubrique, this.passage});

  final int groupe;
  final String marques;
  final String? rubrique;
  final String? passage;

  @override
  State<FicheVidalScreen> createState() => _FicheVidalScreenState();
}

class _FicheVidalScreenState extends State<FicheVidalScreen> {
  final _cible = GlobalKey();
  FicheVidal? _fiche;
  ApiFailure? _echec;
  bool _charge = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_charge) {
      _charge = true;
      _charger();
    }
  }

  Future<void> _charger() async {
    setState(() => _echec = null);
    try {
      final f = await Services.of(context).apiClient.fiche(widget.groupe);
      if (!mounted) return;
      setState(() => _fiche = f);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _cible.currentContext;
        if (c != null && c.mounted) Scrollable.ensureVisible(c, alignment: 0.25);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _echec = e.failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fiche = _fiche;
    final echec = _echec;
    return Scaffold(
      appBar: AppBar(title: Text(l.ficheVidalTitle(widget.marques))),
      body: fiche != null
          ? _Contenu(fiche, marques: widget.marques, rubrique: widget.rubrique, passage: widget.passage, cible: _cible)
          : echec != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(apiFailureMessage(l, echec), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(onPressed: _charger, icon: const Icon(Icons.refresh), label: Text(l.retry)),
                    ]),
                  ),
                )
              : const Center(child: CircularProgressIndicator()),
    );
  }
}

class _Contenu extends StatelessWidget {
  const _Contenu(this.fiche, {required this.marques, required this.rubrique, required this.passage, required this.cible});

  final FicheVidal fiche;
  final String marques;
  final String? rubrique;
  final String? passage;
  final GlobalKey cible;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final discret = theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant);
    // Cible : la ligne au texte exact du passage dans sa rubrique, sinon le titre de la rubrique.
    final rubriqueCible = fiche.rubriques.where((r) => r.code == rubrique).firstOrNull;
    final ligneCible = rubriqueCible?.lignes.where((x) => x.texte == passage).firstOrNull;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24),
      // Contenu VIDAL en français : toujours de gauche à droite, même dans l'interface arabe.
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(fiche.titre, style: theme.textTheme.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(fiche.citation, style: discret),
          for (final r in fiche.rubriques) ...[
            const SizedBox(height: 18),
            Container(
              key: identical(r, rubriqueCible) && ligneCible == null ? cible : null,
              child: Semantics(
                header: true,
                child: Text(r.titre, style: theme.textTheme.titleMedium!.copyWith(color: s.primary, fontWeight: FontWeight.w800)),
              ),
            ),
            const Divider(height: 12),
            for (final x in r.lignes)
              identical(x, ligneCible)
                  ? Container(
                      key: cible,
                      margin: const EdgeInsetsDirectional.symmetric(vertical: 4),
                      padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 10, 8),
                      decoration: BoxDecoration(
                        color: s.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                        border: BorderDirectional(start: BorderSide(color: s.primary, width: 4)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.ficheVidalCited,
                            style: theme.textTheme.labelMedium!.copyWith(color: s.onPrimaryContainer, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        _Ligne(x, couleur: s.onPrimaryContainer),
                      ]),
                    )
                  : _Ligne(x),
          ],
          const SizedBox(height: 20),
          Text(fiche.source, style: discret),
          const SizedBox(height: 4),
          Text(fiche.avertissement, style: discret.copyWith(fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne(this.x, {this.couleur});

  final LigneVidal x;
  final Color? couleur;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = theme.textTheme;
    final texte = switch (x.type) {
      'titre' => Text(x.texte, style: t.titleSmall!.copyWith(fontWeight: FontWeight.w700, color: couleur)),
      'note' => Text(x.texte, style: t.bodySmall!.copyWith(fontStyle: FontStyle.italic, color: couleur)),
      'element' => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('•  ', style: t.bodyLarge!.copyWith(color: couleur)),
          Expanded(child: Text(x.texte, style: t.bodyLarge!.copyWith(color: couleur))),
        ]),
      _ => Text(x.texte, style: t.bodyLarge!.copyWith(color: couleur)),
    };
    final niveau = x.niveau;
    return Padding(
      padding: EdgeInsetsDirectional.only(top: x.type == 'titre' ? 8 : 3, bottom: 3),
      child: niveau != null && x.type == 'grossesse'
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: texte),
              const SizedBox(width: 8),
              PastilleNiveau(niveau),
            ])
          : texte,
    );
  }
}
