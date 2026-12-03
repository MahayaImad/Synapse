import 'analyse.dart' show ProduitRef;
import 'api_client.dart';

export 'analyse.dart' show ProduitRef;

/// Réponse de POST /v1/question : passages VIDAL exacts, chacun cité, choisis par la recherche ou par Claude parmi les
/// résultats de la recherche ; avec Claude, une réponse rédigée dont chaque phrase renvoie à ses extraits (vérifiée
/// par le serveur contre ces extraits : nombres, gravités, négations, noms).
/// Lecture stricte : un extrait sans citation « © VIDAL » rend la réponse invalide (exigence de la licence).

/// Niveau de risque affiché par VIDAL ; valeur inconnue → « incertain », jamais ignorée.
enum NiveauRisque {
  x,
  iii,
  ii,
  i,
  incertain;

  static NiveauRisque? depuis(String? texte) => switch (texte) {
        null => null,
        'X' => x,
        'III' => iii,
        'II' => ii,
        'I' => i,
        _ => incertain,
      };

  String get libelle => switch (this) { x => 'X', iii => 'III', ii => 'II', i => 'I', incertain => '?' };
}

class Extrait {
  const Extrait({required this.groupe, required this.fiche, required this.produits, required this.rubrique,
      required this.rubriqueTitre, required this.contexte, required this.texte, required this.niveau, required this.citation});

  final int groupe;
  final String fiche;
  final List<ProduitRef> produits;
  final String rubrique;
  final String rubriqueTitre;

  /// Titres VIDAL au-dessus du passage (« Posologie > Adulte »).
  final String contexte;

  /// Texte VIDAL exact, affiché tel quel.
  final String texte;
  final NiveauRisque? niveau;
  final String citation;
}

/// Phrase de la réponse rédigée ; `sources` = indices dans `ReponseQuestion.extraits` (au moins un).
class PhraseReponse {
  const PhraseReponse(this.texte, this.sources);

  final String texte;
  final List<int> sources;
}

class ReponseQuestion {
  const ReponseQuestion({required this.hybride, required this.incertain, required this.extraits, required this.source,
      required this.sansFiche, required this.inconnus, required this.avertissement, this.reponse = const [],
      this.parClaude = false});

  /// Réponse rédigée par l'IA à partir des extraits ; vide sans Claude ou si une phrase a été refusée par le serveur.
  final List<PhraseReponse> reponse;

  /// Passages choisis par Claude parmi ceux de la recherche (texte toujours VIDAL exact).
  final bool parClaude;

  /// Recherche par le sens active ; sinon mots-clés seuls.
  final bool hybride;
  final bool incertain;
  final List<Extrait> extraits;
  final String source;
  final List<String> sansFiche;
  final List<String> inconnus;
  final String avertissement;

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'question');

  static ReponseQuestion fromJson(Object? j) {
    if (j
        case {
          'mode': final String mode,
          'incertain': final bool incertain,
          'extraits': final List<Object?> extraits,
          'source': final String source,
          'sans_fiche': final Object sansFiche,
          'inconnus': final Object inconnus,
          'avertissement': final String avertissement,
        }) {
      final liste = [for (final e in extraits) _extrait(e)];
      if (incertain != liste.isEmpty) throw _invalide;
      final reponse = switch (j['reponse']) {
        null => const <PhraseReponse>[],
        final List<Object?> phrases => [for (final p in phrases) _phrase(p, liste.length)],
        _ => throw _invalide,
      };
      return ReponseQuestion(hybride: mode == 'hybride', incertain: incertain, extraits: List.unmodifiable(liste),
          source: source, sansFiche: _textes(sansFiche), inconnus: _textes(inconnus), avertissement: avertissement,
          reponse: List.unmodifiable(reponse), parClaude: j['selection'] == 'claude');
    }
    throw _invalide;
  }

  static PhraseReponse _phrase(Object? j, int nbExtraits) {
    if (j case {'texte': final String texte, 'sources': final List<Object?> sources}
        when texte.trim().isNotEmpty &&
            sources.isNotEmpty &&
            sources.every((i) => i is int && i >= 0 && i < nbExtraits)) {
      return PhraseReponse(texte.trim(), List.unmodifiable(sources.cast<int>()));
    }
    throw _invalide;
  }

  static List<String> _textes(Object? j) =>
      j is List && j.every((x) => x is String) ? List.unmodifiable(j.cast<String>()) : throw _invalide;

  static Extrait _extrait(Object? j) {
    if (j
        case {
          'groupe': final int groupe,
          'fiche': final String fiche,
          'produits': final List<Object?> produits,
          'rubrique': final String rubrique,
          'rubrique_titre': final String rubriqueTitre,
          'contexte': final String contexte,
          'texte': final String texte,
          'citation': final String citation,
        } when citation.startsWith('© VIDAL')) {
      final niveau = j['niveau'];
      if (niveau != null && niveau is! String) throw _invalide;
      return Extrait(
        groupe: groupe,
        fiche: fiche,
        produits: [
          for (final p in produits)
            switch (p) { {'id': final String id, 'marque': final String m} => ProduitRef(id, m), _ => throw _invalide },
        ],
        rubrique: rubrique,
        rubriqueTitre: rubriqueTitre,
        contexte: contexte,
        texte: texte,
        niveau: NiveauRisque.depuis(niveau as String?),
        citation: citation,
      );
    }
    throw _invalide;
  }
}
