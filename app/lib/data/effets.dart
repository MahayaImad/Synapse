import 'api_client.dart';

/// Résultat de POST /v1/effets : effets indésirables VIDAL (RCP) des produits de l'ordonnance, par appareil.
/// Données VIDAL telles quelles, aucun LLM. Lecture stricte : un élément mal formé rend toute la réponse invalide.

class ProduitEffets {
  const ProduitEffets({required this.id, required this.marque, required this.liaisonAVerifier, required this.sansDonnees});

  final String id;
  final String marque;

  /// Rattachement aux groupes VIDAL à confirmer : « correspondance à vérifier ».
  final bool liaisonAVerifier;

  /// Aucun effet indésirable VIDAL pour ce produit (non relié ou non renseigné) : jamais « aucun effet ».
  final bool sansDonnees;
}

/// Un médicament qui cite l'effet, avec la fréquence VIDAL (null : non précisée).
class Citation {
  const Citation(this.id, this.frequence);

  final String id;
  final int? frequence;
}

class Effet {
  const Effet({required this.id, required this.nom, required this.produits});

  final int id;
  final String nom;
  final List<Citation> produits;
}

class Appareil {
  const Appareil({required this.id, required this.nom, required this.effets});

  /// Null : effets que VIDAL ne range dans aucun appareil (« Non classé »).
  final int? id;
  final String nom;
  final List<Effet> effets;
}

class Frequence {
  const Frequence({required this.id, required this.nom, required this.rang});

  final int id;
  final String nom;

  /// 1 = la plus fréquente.
  final int rang;
}

/// Valeur de filtre pour une fréquence non précisée par VIDAL.
abstract final class FiltreFrequence {
  static const nonPrecisee = -1;
}

class ResultatEffets {
  const ResultatEffets({required this.produits, required this.appareils, required this.frequences,
      required this.inconnus, required this.source, required this.avertissement});

  final List<ProduitEffets> produits;
  final List<Appareil> appareils;

  /// De la plus fréquente à la moins fréquente.
  final List<Frequence> frequences;

  /// Identifiants absents de la publication du serveur.
  final List<String> inconnus;
  final String source;
  final String avertissement;

  String? libelleFrequence(int? id) {
    for (final f in frequences) {
      if (f.id == id) return f.nom;
    }
    return null;
  }

  int _rang(int filtre) {
    if (filtre == FiltreFrequence.nonPrecisee) return 1 << 30;
    for (final f in frequences) {
      if (f.id == filtre) return f.rang;
    }
    return 1 << 29;
  }

  /// Effets du médicament [produit] (null : toute l'ordonnance) cités à l'une des [frequences] (vide : toutes ;
  /// [FiltreFrequence.nonPrecisee] pour une fréquence non précisée). Un effet retenu garde tous les médicaments
  /// de la portée qui le citent, avec leur fréquence.
  VueEffets vue({String? produit, Set<int> frequences = const {}}) {
    int cle(int? f) => f ?? FiltreFrequence.nonPrecisee;
    final presentes = <int>{};
    final appareils = <Appareil>[];
    for (final a in this.appareils) {
      final effets = <Effet>[];
      for (final e in a.effets) {
        final cites = [for (final c in e.produits) if (produit == null || c.id == produit) c];
        if (cites.isEmpty) continue;
        presentes.addAll(cites.map((c) => cle(c.frequence)));
        if (frequences.isNotEmpty && !cites.any((c) => frequences.contains(cle(c.frequence)))) continue;
        effets.add(Effet(id: e.id, nom: e.nom, produits: cites));
      }
      if (effets.isNotEmpty) appareils.add(Appareil(id: a.id, nom: a.nom, effets: effets));
    }
    return VueEffets(appareils, presentes.toList()..sort((a, b) => _rang(a).compareTo(_rang(b))));
  }

  static ResultatEffets fromJson(Object? j) {
    if (j
        case {
          'produits': final List<Object?> produits,
          'appareils': final List<Object?> appareils,
          'frequences': final List<Object?> frequences,
          'inconnus': final List<Object?> inconnus,
          'source': final String source,
          'avertissement': final String avertissement,
        }) {
      return ResultatEffets(
        produits: List.unmodifiable(produits.map(_produit)),
        appareils: List.unmodifiable(appareils.map(_appareil)),
        frequences: List.unmodifiable(frequences.map(_frequence)),
        inconnus: inconnus.every((x) => x is String) ? List.unmodifiable(inconnus.cast<String>()) : throw _invalide,
        source: source,
        avertissement: avertissement,
      );
    }
    throw _invalide;
  }

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'effets');

  static ProduitEffets _produit(Object? j) => switch (j) {
        {'id': final String id, 'marque': final String m, 'liaison_a_verifier': final bool l, 'sans_donnees': final bool s} =>
          ProduitEffets(id: id, marque: m, liaisonAVerifier: l, sansDonnees: s),
        _ => throw _invalide,
      };

  static Citation _citation(Object? j) => switch (j) {
        {'id': final String id, 'frequence': final int? f} => Citation(id, f),
        _ => throw _invalide,
      };

  static Effet _effet(Object? j) => switch (j) {
        {'id': final int id, 'nom': final String nom, 'produits': final List<Object?> p} when p.isNotEmpty =>
          Effet(id: id, nom: nom, produits: List.unmodifiable(p.map(_citation))),
        _ => throw _invalide,
      };

  static Appareil _appareil(Object? j) => switch (j) {
        {'id': final int? id, 'nom': final String nom, 'effets': final List<Object?> e} =>
          Appareil(id: id, nom: nom, effets: List.unmodifiable(e.map(_effet))),
        _ => throw _invalide,
      };

  static Frequence _frequence(Object? j) => switch (j) {
        {'id': final int id, 'nom': final String nom, 'rang': final int rang} => Frequence(id: id, nom: nom, rang: rang),
        _ => throw _invalide,
      };
}

/// Effets retenus par la portée et le filtre en cours.
class VueEffets {
  VueEffets(this.appareils, this.frequencesPresentes);

  /// Dans l'ordre du serveur (A→Z).
  final List<Appareil> appareils;

  /// Fréquences citées dans la portée (avant filtre), de la plus à la moins fréquente ; non précisée en dernier.
  final List<int> frequencesPresentes;

  int get total => appareils.fold(0, (n, a) => n + a.effets.length);

  /// Effets cités par au moins deux médicaments : du plus partagé au moins partagé, puis A→Z.
  late final List<Effet> communs = [
    for (final a in appareils)
      for (final e in a.effets)
        if (e.produits.length > 1) e
  ]..sort((a, b) {
      final n = b.produits.length.compareTo(a.produits.length);
      return n != 0 ? n : cleTri(a.nom).compareTo(cleTri(b.nom));
    });

  /// A→Z ; « Non classé » en dernier.
  List<Appareil> get parNom => [...appareils]..sort(_parNom);

  /// Du plus grand nombre d'effets au plus petit, puis A→Z ; « Non classé » en dernier.
  List<Appareil> get parNombre => [...appareils]..sort((a, b) {
      if ((a.id == null) != (b.id == null)) return a.id == null ? 1 : -1;
      final n = b.effets.length.compareTo(a.effets.length);
      return n != 0 ? n : _parNom(a, b);
    });

  static int _parNom(Appareil a, Appareil b) {
    if ((a.id == null) != (b.id == null)) return a.id == null ? 1 : -1;
    return cleTri(a.nom).compareTo(cleTri(b.nom));
  }
}

/// Clé de tri alphabétique française : minuscules, sans accents.
String cleTri(String s) {
  const accents = {'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'î': 'i', 'ï': 'i',
      'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ÿ': 'y', 'œ': 'oe', 'æ': 'ae'};
  return s.toLowerCase().split('').map((c) => accents[c] ?? c).join();
}
