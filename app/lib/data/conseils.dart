import 'api_client.dart';

/// Résultat de POST /v1/conseils : conseils au patient rédigés à l'avance à partir des fiches VIDAL, par produit.
/// Démonstration : des conseils « à valider » peuvent être servis ; l'écran le signale. Lecture stricte.

enum ThemeConseil {
  prise,
  information,
  mesures,
  alimentation,
  conduite,
  soleil,
  alerte,
  surveillance,
  grossesse;

  static ThemeConseil? depuis(String s) => values.where((t) => t.name == s).firstOrNull;
}

/// Passage VIDAL exact sur lequel repose un conseil (ouvre la fiche au passage).
class SourceConseil {
  const SourceConseil({required this.groupe, required this.rubrique, required this.contexte, required this.texte,
      required this.citation});

  final int groupe;
  final String rubrique;
  final String contexte;
  final String texte;
  final String citation;

  String get rubriqueTitre => contexte.split(' > ').first;
}

class ConseilPatient {
  const ConseilPatient({required this.theme, required this.texteFr, required this.texteAr, required this.aValider,
      required this.sources});

  final ThemeConseil theme;
  final String texteFr;
  final String texteAr;

  /// Généré, pas encore validé par un pharmacien (démonstration).
  final bool aValider;
  final List<SourceConseil> sources;
}

class ProduitConseils {
  const ProduitConseils({required this.id, required this.marque, required this.conseils});

  final String id;
  final String marque;
  final List<ConseilPatient> conseils;
}

class ResultatConseils {
  const ResultatConseils({required this.produits, required this.inconnus, required this.aValider, required this.source,
      required this.avertissement});

  final List<ProduitConseils> produits;
  final List<String> inconnus;

  /// Au moins un conseil affiché n'est pas validé.
  final bool aValider;
  final String source;
  final String avertissement;

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'conseils');

  static ResultatConseils fromJson(Object? j) {
    if (j
        case {
          'produits': final List<Object?> produits,
          'inconnus': final List<Object?> inconnus,
          'a_valider': final bool aValider,
          'source': final String source,
          'avertissement': final String avertissement,
        } when source.startsWith('© VIDAL') && inconnus.every((x) => x is String)) {
      return ResultatConseils(
        produits: List.unmodifiable(produits.map(_produit)),
        inconnus: List.unmodifiable(inconnus.cast<String>()),
        aValider: aValider,
        source: source,
        avertissement: avertissement,
      );
    }
    throw _invalide;
  }

  static ProduitConseils _produit(Object? j) => switch (j) {
        {'id': final String id, 'marque': final String m, 'conseils': final List<Object?> c} =>
          ProduitConseils(id: id, marque: m, conseils: List.unmodifiable(c.map(_conseil).nonNulls)),
        _ => throw _invalide,
      };

  /// Thème inconnu (serveur plus récent) : conseil ignoré plutôt que mal rangé.
  static ConseilPatient? _conseil(Object? j) {
    if (j
        case {
          'theme': final String theme,
          'texte_fr': final String fr,
          'texte_ar': final String ar,
          'statut': final String statut,
          'sources': final List<Object?> sources,
        } when fr.trim().isNotEmpty && sources.isNotEmpty) {
      final t = ThemeConseil.depuis(theme);
      final s = List<SourceConseil>.unmodifiable(sources.map(_source));
      if (t == null) return null;
      return ConseilPatient(theme: t, texteFr: fr.trim(), texteAr: ar.trim(), aValider: statut != 'valide', sources: s);
    }
    throw _invalide;
  }

  static SourceConseil _source(Object? j) => switch (j) {
        {
          'groupe': final int g,
          'rubrique': final String r,
          'contexte': final String ctx,
          'texte': final String t,
          'citation': final String c,
        } when c.startsWith('© VIDAL') =>
          SourceConseil(groupe: g, rubrique: r, contexte: ctx, texte: t, citation: c),
        _ => throw _invalide,
      };
}
