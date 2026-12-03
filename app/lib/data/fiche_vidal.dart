import 'api_client.dart';
import 'question.dart' show NiveauRisque;

/// Fiche VIDAL complète d'un groupe DCI (GET /v1/fiches/{groupe}) : texte exact par rubrique, toujours citée.
/// Ouverte depuis une référence de réponse, sur le passage cité.
class LigneVidal {
  const LigneVidal({required this.type, required this.texte, this.niveau});

  /// titre | texte | element | note | grossesse
  final String type;
  final String texte;
  final NiveauRisque? niveau;
}

class RubriqueVidal {
  const RubriqueVidal({required this.code, required this.titre, required this.lignes});

  final String code;
  final String titre;
  final List<LigneVidal> lignes;
}

class FicheVidal {
  const FicheVidal({required this.groupe, required this.titre, required this.citation, required this.source,
      required this.rubriques, required this.avertissement});

  final int groupe;
  final String titre;
  final String citation;
  final String source;
  final List<RubriqueVidal> rubriques;
  final String avertissement;

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'fiche');

  static FicheVidal fromJson(Object? j) {
    if (j
        case {
          'groupe': final int groupe,
          'titre': final String titre,
          'citation': final String citation,
          'source': final String source,
          'rubriques': final List<Object?> rubriques,
          'avertissement': final String avertissement,
        } when citation.startsWith('© VIDAL') && source.startsWith('© VIDAL')) {
      return FicheVidal(groupe: groupe, titre: titre, citation: citation, source: source,
          rubriques: List.unmodifiable([for (final r in rubriques) _rubrique(r)]), avertissement: avertissement);
    }
    throw _invalide;
  }

  static NiveauRisque? _niveau(Object? n) => n == null ? null : (n is String ? NiveauRisque.depuis(n) : throw _invalide);

  static RubriqueVidal _rubrique(Object? j) {
    if (j
        case {
          'code': final String code,
          'titre': final String titre,
          'blocs': final List<Object?> blocs,
          'grossesse': final List<Object?> grossesse,
        }) {
      return RubriqueVidal(code: code, titre: titre, lignes: List.unmodifiable([
        for (final b in blocs)
          switch (b) {
            {'type': final String type, 'texte': final String texte} => LigneVidal(type: type, texte: texte, niveau: _niveau(b['niveau'])),
            _ => throw _invalide,
          },
        for (final g in grossesse)
          switch (g) {
            {'texte': final String texte} => LigneVidal(type: 'grossesse', texte: texte, niveau: _niveau(g['niveau'])),
            _ => throw _invalide,
          },
      ]));
    }
    throw _invalide;
  }
}
