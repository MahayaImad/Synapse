import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../data/ordonnance.dart';
import '../../data/product.dart';
import '../../l10n/app_localizations.dart';
import '../../lecture/appariement.dart';
import '../../lecture/lecture.dart';
import '../../lecture/reconnaissance.dart';
import '../../lecture/service_lecture.dart';
import '../../services.dart';
import '../analysis/ajout.dart' show voirAnalyseDepuis;
import '../widgets/status_chip.dart';

/// Lecture d'une ordonnance imprimée sur le téléphone : choix de l'image, lecture, puis validation ligne par ligne.
/// L'image et le texte lu restent en mémoire ; le fichier temporaire est supprimé dès la lecture.
Future<void> lireUneOrdonnance(BuildContext context) async {
  final services = Services.of(context);
  services.lecture.preparer(services.store.db);
  final source = await showModalBottomSheet<SourceImage>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _ChoixSource(),
  );
  if (source == null || !context.mounted) return;
  final chemin = await services.lecture.choisirImage(source);
  if (chemin == null || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LectureScreen(chemin: chemin)));
}

class _ChoixSource extends StatelessWidget {
  const _ChoixSource();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final discret = theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(l.lectureSourceTitre, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(l.lectureConseil, style: discret),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, SourceImage.appareil),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(l.lecturePhoto),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, SourceImage.galerie),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(l.lectureGalerie),
          ),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 2, end: 8),
              child: Icon(Icons.lock_outline, size: 18, color: theme.colorScheme.onSurfaceVariant),
            ),
            Expanded(child: Text(l.lectureConfidentialite, style: discret)),
          ]),
        ]),
      ),
    );
  }
}

/// Choix du pharmacien pour une ligne : produit retenu (ou aucun) et ajout coché.
class _Choix {
  _Choix(this.ligne)
      : produit = ligne.reconnue.produit,
        ajouter = ligne.reconnue.produit != null;

  final LignePrescription ligne;
  Product? produit;
  bool ajouter;
}

class LectureScreen extends StatefulWidget {
  const LectureScreen({super.key, required this.chemin});

  /// Image temporaire, supprimée après la lecture.
  final String chemin;

  @override
  State<LectureScreen> createState() => _LectureScreenState();
}

class _LectureScreenState extends State<LectureScreen> {
  ui.Image? _image;
  List<_Choix>? _choix;
  bool _echec = false;

  /// Étape et message technique de l'échec (sans texte lu ni donnée patient).
  String _detail = '';
  bool _lancee = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_lancee) {
      _lancee = true;
      _lire();
    }
  }

  Future<void> _lire() async {
    final services = Services.of(context);
    final fichier = File(widget.chemin);
    try {
      final ui.Image image;
      try {
        final codec = await ui.instantiateImageCodec(await fichier.readAsBytes());
        image = (await codec.getNextFrame()).image;
      } catch (e) {
        throw EchecLecture(EtapeLecture.image, e);
      }
      final lignes = await services.lecture.lire(widget.chemin, services.store.db);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image = image;
        _choix = [for (final l in lignes) _Choix(l)];
      });
    } catch (e) {
      final (etape, cause) = e is EchecLecture ? (e.etape, e.cause) : (null, e);
      final texte = '${etape?.name ?? 'autre'} · ${cause.runtimeType} · $cause';
      if (mounted) {
        setState(() {
          _echec = true;
          _detail = texte.length > 400 ? texte.substring(0, 400) : texte;
        });
      }
    } finally {
      try {
        if (fichier.existsSync()) fichier.deleteSync();
      } on FileSystemException {
        // fichier déjà retiré par le système
      }
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _changer(_Choix c) async {
    final p = await showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => _FeuilleChoix(c.ligne.reconnue, choisi: c.produit),
    );
    if (p != null) {
      setState(() {
        c.produit = p;
        c.ajouter = true;
      });
    }
  }

  void _ajouter() {
    final services = Services.of(context);
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final voir = voirAnalyseDepuis(context);
    var n = 0;
    for (final c in _choix ?? const <_Choix>[]) {
      if (c.ajouter && c.produit != null && services.ordonnance.ajouter(c.produit!) == AjoutResultat.ajoute) n++;
    }
    Navigator.of(context).pop();
    voir();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l.lectureAjoutes(n))));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final choix = _choix;
    final image = _image;
    final retenus = choix?.where((c) => c.ajouter && c.produit != null).length ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(l.lectureTitre)),
      body: _echec
          ? _Message(l.lectureEchec, detail: _detail, onReprendre: () => _reprendre(context))
          : choix == null || image == null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Semantics(liveRegion: true, child: Text(l.lectureEnCours, style: theme.textTheme.bodyLarge)),
                  ]),
                )
              : choix.isEmpty
                  ? _Message(l.lectureAucune, onReprendre: () => _reprendre(context))
                  : ListView(padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 24), children: [
                      Text(l.lectureVerifier,
                          style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 12),
                      for (final c in choix) ...[
                        _CarteLigne(c, image: image, onChanger: () => _changer(c),
                            onAjouter: (v) => setState(() => c.ajouter = v)),
                        const SizedBox(height: 12),
                      ],
                    ]),
      bottomNavigationBar: choix == null || choix.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 12),
                child: FilledButton(onPressed: retenus == 0 ? null : _ajouter, child: Text(l.lectureAjouter(retenus))),
              ),
            ),
    );
  }

  void _reprendre(BuildContext context) {
    Navigator.of(context).pop();
    lireUneOrdonnance(context);
  }
}

class _Message extends StatelessWidget {
  const _Message(this.texte, {required this.onReprendre, this.detail = ''});

  final String texte;
  final VoidCallback onReprendre;

  /// Diagnostic technique à transmettre (étape et message de l'erreur).
  final String detail;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.document_scanner_outlined, size: 48, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(texte, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          FilledButton.icon(onPressed: onReprendre, icon: const Icon(Icons.photo_camera_outlined), label: Text(l.lectureReprendre)),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(l.lectureDetail, style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            SelectableText(detail,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ]),
      ),
    );
  }
}

String _libelle(Product p) => [p.marque, p.dosage, p.forme].where((s) => s.trim().isNotEmpty).join(' · ');

class _CarteLigne extends StatelessWidget {
  const _CarteLigne(this.c, {required this.image, required this.onChanger, required this.onAjouter});

  final _Choix c;
  final ui.Image image;
  final VoidCallback onChanger;
  final ValueChanged<bool> onAjouter;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final r = c.ligne.reconnue;
    final identifiee = r.statut == StatutLigne.identifiee;
    final discret = theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant);
    final produit = c.produit;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: s.outlineVariant)),
      color: s.surfaceContainerLowest,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Ligne de l'image, telle que lue : le pharmacien compare
        ExcludeSemantics(child: DecoupageImage(image, c.ligne.cadre)),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(identifiee ? Icons.check_circle_outline : Icons.help_outline, size: 18,
                  color: identifiee ? s.primary : s.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(identifiee ? l.lectureIdentifiee : l.lectureAConfirmer,
                  style: theme.textTheme.labelLarge!.copyWith(color: identifiee ? s.primary : s.onSurfaceVariant)),
            ]),
            const SizedBox(height: 4),
            Text(l.lectureLu(r.texte), style: discret),
            if (c.ligne.posologie.isNotEmpty) Text(l.lecturePosologie(c.ligne.posologie), style: discret),
            if (r.dosageIncoherent) Text(l.lectureDosageIncoherent, style: discret),
            if (r.formeIncoherente) Text(l.lectureFormeIncoherente, style: discret),
            if (produit == null && r.type == TypeNom.dci) Text(l.lectureDci, style: discret),
          ]),
        ),
        if (produit != null) ...[
          CheckboxListTile(
            value: c.ajouter,
            onChanged: (v) => onAjouter(v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(_libelle(produit), style: theme.textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
            subtitle: produit.statut == ProductStatus.enVigueur
                ? null
                : Align(alignment: AlignmentDirectional.centerStart, child: StatusChip(produit.statut)),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: onChanger, icon: const Icon(Icons.swap_horiz), label: Text(l.lectureChanger)),
            ),
          ),
        ] else
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: onChanger,
                icon: const Icon(Icons.list_alt),
                label: Text(l.lectureChoisir),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Zone [cadre] de l'image, élargie de quelques pixels, à la largeur disponible.
class DecoupageImage extends StatelessWidget {
  const DecoupageImage(this.image, this.cadre, {super.key});

  final ui.Image image;
  final Rect cadre;

  @override
  Widget build(BuildContext context) {
    final bornes = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final zone = cadre.inflate(8).intersect(bornes);
    if (zone.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, c) {
      final h = (c.maxWidth * zone.height / zone.width).clamp(36.0, 84.0);
      return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        child: SizedBox(width: c.maxWidth, height: h, child: CustomPaint(painter: _Peintre(image, zone))),
      );
    });
  }
}

class _Peintre extends CustomPainter {
  _Peintre(this.image, this.zone);

  final ui.Image image;
  final Rect zone;

  @override
  void paint(Canvas canvas, Size size) {
    // Contenue sans déformation, alignée à gauche
    final echelle = [size.width / zone.width, size.height / zone.height].reduce((a, b) => a < b ? a : b);
    final dst = Rect.fromLTWH(0, (size.height - zone.height * echelle) / 2, zone.width * echelle, zone.height * echelle);
    canvas.drawImageRect(image, zone, dst, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_Peintre old) => old.image != image || old.zone != zone;
}

/// Propositions d'une ligne : présentations d'une marque, ou groupes d'équivalents d'une DCI.
class _FeuilleChoix extends StatelessWidget {
  const _FeuilleChoix(this.r, {required this.choisi});

  final LigneReconnue r;
  final Product? choisi;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return ListView(padding: const EdgeInsetsDirectional.fromSTEB(0, 0, 0, 24), shrinkWrap: true, children: [
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
        child: Text(l.lectureChoixTitre, style: theme.textTheme.titleLarge),
      ),
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
        child: Text(l.lectureLu(r.texte), style: theme.textTheme.bodySmall!.copyWith(color: s.onSurfaceVariant)),
      ),
      for (final p in r.propositions) ...[
        if (p.type == TypeNom.dci)
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 4),
            child: Semantics(
              header: true,
              child: Text(l.lectureGroupe(p.nom, p.dosage, p.forme),
                  style: theme.textTheme.titleSmall!.copyWith(color: s.primary, fontWeight: FontWeight.w700)),
            ),
          ),
        for (final produit in p.produits)
          ListTile(
            selected: produit.id == choisi?.id,
            title: Text(_libelle(produit)),
            subtitle: Text(produit.conditionnement),
            trailing: StatusChip(produit.statut),
            onTap: () => Navigator.pop(context, produit),
          ),
      ],
    ]);
  }
}
