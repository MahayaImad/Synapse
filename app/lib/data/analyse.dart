import 'api_client.dart';
import 'gravite.dart';

export 'gravite.dart';

/// Résultat de POST /v1/analyse. Lecture stricte : un élément mal formé rend toute la réponse invalide,
/// pour qu'aucune alerte ne soit jamais ignorée en silence.

/// Niveau affiché et filtrable : les quatre gravités VIDAL, plus « incertain » pour un code inconnu.
enum Niveau {
  ci,
  ad,
  pe,
  apc,
  incertain;

  /// Null pour « incertain ».
  Gravite? get gravite => switch (this) {
        ci => Gravite.ci,
        ad => Gravite.ad,
        pe => Gravite.pe,
        apc => Gravite.apc,
        incertain => null,
      };
}

class ProduitRef {
  const ProduitRef(this.id, this.marque);

  final String id;
  final String marque;
}

class Alerte {
  const Alerte({required this.produitA, required this.produitB, required this.code, required this.libelle,
      required this.risque, required this.conduite, required this.classes, required this.liaisonAVerifier,
      required this.source});

  final ProduitRef produitA;
  final ProduitRef produitB;

  /// Code VIDAL reçu (40, 30, 20, 10…).
  final int code;
  final String libelle;
  final String risque;
  final String conduite;
  final List<String> classes;

  /// Rattachement d'un des produits aux classes VIDAL à confirmer : « correspondance à vérifier ».
  final bool liaisonAVerifier;
  final String source;

  /// Null : code inconnu, affiché « incertain » avec [libelle].
  Gravite? get gravite => graviteDe(code);

  Niveau get niveau => switch (gravite) {
        Gravite.ci => Niveau.ci,
        Gravite.ad => Niveau.ad,
        Gravite.pe => Niveau.pe,
        Gravite.apc => Niveau.apc,
        null => Niveau.incertain,
      };

  /// Identifie l'alerte d'une analyse à l'autre (case « J'ai pris en compte »).
  String get cle => [produitA.id, produitB.id, code, libelle, risque, conduite].join('\u0000');
}

/// Pourquoi un produit n'a pas pu être vérifié.
enum Couverture {
  /// Aucune substance du produit dans VIDAL.
  aucune,

  /// Certaines substances seulement ([NonVerifiable.manquants] : les autres).
  partielle,

  /// Rattachement aux classes VIDAL à confirmer, aucune classe retenue.
  liaisonAVerifier,

  /// Valeur nouvelle du serveur : texte reçu affiché tel quel.
  autre;

  static Couverture depuis(String texte) => switch (texte) {
        'aucun' => aucune,
        'partiel' => partielle,
        'liaison à vérifier, aucune classe' => liaisonAVerifier,
        _ => autre,
      };
}

class NonVerifiable {
  const NonVerifiable({required this.id, required this.marque, required this.couvertureTexte, required this.manquants});

  final String id;
  final String marque;
  final String couvertureTexte;
  final List<String> manquants;

  Couverture get couverture => Couverture.depuis(couvertureTexte);
}

class ResultatAnalyse {
  const ResultatAnalyse({required this.source, required this.alertes, required this.nonVerifiables,
      required this.inconnus, required this.avertissement});

  final String source;

  /// Triées par le serveur : gravité décroissante puis marques.
  final List<Alerte> alertes;
  final List<NonVerifiable> nonVerifiables;

  /// Identifiants absents de la publication du serveur (versions de nomenclature différentes).
  final List<String> inconnus;
  final String avertissement;

  /// Tous les produits ont été vérifiés et aucune correspondance n'est à confirmer.
  bool get complet => nonVerifiables.isEmpty && inconnus.isEmpty && !alertes.any((a) => a.liaisonAVerifier);

  int compte(Niveau n) => alertes.where((a) => a.niveau == n).length;

  /// Seul cas où « Aucune interaction trouvée » peut s'afficher.
  bool get aucuneInteraction => alertes.isEmpty && complet;

  static ResultatAnalyse fromJson(Object? j) {
    if (j
        case {
          'source': final String source,
          'alertes': final List<Object?> alertes,
          'non_verifiables': final List<Object?> nonVerif,
          'inconnus': final List<Object?> inconnus,
          'avertissement': final String avertissement,
        }) {
      return ResultatAnalyse(
        source: source,
        alertes: [for (final a in alertes) _alerte(a)],
        nonVerifiables: [for (final n in nonVerif) _nonVerifiable(n)],
        inconnus: _textes(inconnus),
        avertissement: avertissement,
      );
    }
    throw _invalide;
  }

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'analyse');

  static ProduitRef _produit(Object? j) => switch (j) {
        {'id': final String id, 'marque': final String m} => ProduitRef(id, m),
        _ => throw _invalide,
      };

  static List<String> _textes(Object? j) =>
      j is List && j.every((x) => x is String) ? List.unmodifiable(j.cast<String>()) : throw _invalide;

  static Alerte _alerte(Object? j) {
    if (j
        case {
          'produit_a': final Object a,
          'produit_b': final Object b,
          'gravite': final int code,
          'libelle': final String libelle,
          'risque': final String risque,
          'conduite': final String conduite,
          'classes': final Object classes,
          'liaison_a_verifier': final bool liaison,
          'source': final String source,
        }) {
      return Alerte(produitA: _produit(a), produitB: _produit(b), code: code, libelle: libelle, risque: risque,
          conduite: conduite, classes: _textes(classes), liaisonAVerifier: liaison, source: source);
    }
    throw _invalide;
  }

  static NonVerifiable _nonVerifiable(Object? j) {
    if (j case {'id': final String id, 'marque': final String m, 'couverture': final String c, 'manquants': final Object x}) {
      return NonVerifiable(id: id, marque: m, couvertureTexte: c, manquants: _textes(x));
    }
    throw _invalide;
  }
}
