import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'fiche_vidal.dart';

/// Axone : assistant conversationnel limité aux fiches VIDAL (POST /v1/axone).
/// La conversation vit en mémoire seulement : rien n'est enregistré, ni sur le téléphone ni sur le serveur.

/// Passage VIDAL exact, cité (exigence de la licence).
class ExtraitVidal {
  const ExtraitVidal({required this.groupe, required this.fiche, required this.medicaments, required this.rubrique,
      required this.rubriqueTitre, required this.contexte, required this.texte, required this.niveau, required this.citation});

  final int groupe;
  final String fiche;

  /// Médicaments de la conversation ou de l'ordonnance concernés par cette fiche.
  final List<String> medicaments;
  final String rubrique;
  final String rubriqueTitre;

  /// Titres VIDAL au-dessus du passage (« Posologie > Adulte »).
  final String contexte;
  final String texte;
  final NiveauRisque? niveau;
  final String citation;
}

/// Phrase de la réponse ; `sources` = indices dans `ReponseAxone.extraits` (vide : phrase de conversation, sans
/// contenu médical, vérifiée comme telle par le serveur).
class PhraseAxone {
  const PhraseAxone(this.texte, this.sources);

  final String texte;
  final List<int> sources;
}

/// Médicament pris en compte pour ce tour.
class MedicamentAxone {
  const MedicamentAxone({required this.nom, required this.deLOrdonnance, required this.aUneFiche});

  final String nom;
  final bool deLOrdonnance;
  final bool aUneFiche;
}

class ReponseAxone {
  const ReponseAxone({required this.reponse, required this.extraits, required this.medicaments, required this.parClaude,
      required this.incertain, required this.source, required this.avertissement, this.retirees = 0});

  final List<PhraseAxone> reponse;
  final List<ExtraitVidal> extraits;
  final List<MedicamentAxone> medicaments;
  final bool parClaude;
  final bool incertain;

  /// Phrases retirées par la vérification du serveur (non vérifiables contre les passages cités).
  final int retirees;
  final String source;
  final String avertissement;

  /// Texte renvoyé au serveur comme tour précédent (contexte des relances).
  String get resume {
    final t = reponse.isNotEmpty
        ? reponse.map((p) => p.texte).join(' ')
        : extraits.isNotEmpty
            ? 'Extraits VIDAL proposés : ${extraits.map((e) => '${e.medicaments.join(', ')} (${e.rubriqueTitre})').join(' ; ')}.'
            : 'Je ne trouve pas cette information dans les fiches VIDAL.';
    return t.length > 4000 ? t.substring(0, 4000) : t;
  }

  static const _invalide = ApiException(ApiFailure.invalidResponse, 'axone');

  static ReponseAxone fromJson(Object? j) {
    if (j
        case {
          'reponse': final List<Object?> reponse,
          'extraits': final List<Object?> extraits,
          'medicaments': final List<Object?> medicaments,
          'selection': final String selection,
          'incertain': final bool incertain,
          'source': final String source,
          'avertissement': final String avertissement,
        } when source.startsWith('© VIDAL')) {
      final liste = [for (final e in extraits) _extrait(e)];
      final phrases = [for (final p in reponse) _phrase(p, liste.length)];
      if (incertain != (phrases.isEmpty && liste.isEmpty)) throw _invalide;
      final retirees = j['retirees'] ?? 0; // absent d'un serveur plus ancien
      if (retirees is! int || retirees < 0) throw _invalide;
      return ReponseAxone(
        reponse: List.unmodifiable(phrases),
        extraits: List.unmodifiable(liste),
        medicaments: List.unmodifiable([
          for (final m in medicaments)
            switch (m) {
              {'nom': final String nom, 'origine': final String origine, 'fiche': final bool fiche} =>
                MedicamentAxone(nom: nom, deLOrdonnance: origine == 'ordonnance', aUneFiche: fiche),
              _ => throw _invalide,
            },
        ]),
        parClaude: selection == 'claude',
        incertain: incertain,
        source: source,
        avertissement: avertissement,
        retirees: retirees,
      );
    }
    throw _invalide;
  }

  static PhraseAxone _phrase(Object? j, int nbExtraits) {
    if (j case {'texte': final String texte, 'sources': final List<Object?> sources}
        when texte.trim().isNotEmpty && sources.every((i) => i is int && i >= 0 && i < nbExtraits)) {
      return PhraseAxone(texte.trim(), List.unmodifiable(sources.cast<int>()));
    }
    throw _invalide;
  }

  static ExtraitVidal _extrait(Object? j) {
    if (j
        case {
          'groupe': final int groupe,
          'fiche': final String fiche,
          'medicaments': final List<Object?> medicaments,
          'rubrique': final String rubrique,
          'rubrique_titre': final String rubriqueTitre,
          'contexte': final String contexte,
          'texte': final String texte,
          'citation': final String citation,
        } when citation.startsWith('© VIDAL') && medicaments.every((m) => m is String)) {
      final niveau = j['niveau'];
      if (niveau != null && niveau is! String) throw _invalide;
      return ExtraitVidal(groupe: groupe, fiche: fiche, medicaments: List.unmodifiable(medicaments.cast<String>()),
          rubrique: rubrique, rubriqueTitre: rubriqueTitre, contexte: contexte, texte: texte,
          niveau: NiveauRisque.depuis(niveau as String?), citation: citation);
    }
    throw _invalide;
  }
}

sealed class Bulle {
  const Bulle();
}

class BullePharmacien extends Bulle {
  const BullePharmacien(this.texte);

  final String texte;
}

class BulleAxone extends Bulle {
  const BulleAxone(this.r);

  final ReponseAxone r;
}

typedef EnvoiAxone = Future<ReponseAxone> Function(List<String> produits, List<Map<String, String>> messages);

/// Conversation en cours avec Axone (mémoire seulement, effacée à la fermeture de l'app ou par « Nouvelle »).
class ConversationAxone extends ChangeNotifier {
  ConversationAxone(this._envoi);

  final EnvoiAxone _envoi;
  final List<Bulle> _bulles = [];
  bool _enCours = false;
  ApiFailure? _echec;
  int _generation = 0;

  List<Bulle> get bulles => List.unmodifiable(_bulles);
  bool get enCours => _enCours;

  /// Échec du dernier envoi (la question reste affichée, « Réessayer » la renvoie).
  ApiFailure? get echec => _echec;

  static const maxTours = 20;

  /// Envoie une question ; la question restée sans réponse après un échec est remplacée.
  Future<void> envoyer(String texte, List<String> produits) async {
    final q = texte.trim();
    if (q.length < 2 || _enCours) return;
    if (_bulles.isNotEmpty && _bulles.last is BullePharmacien) _bulles.removeLast();
    _bulles.add(BullePharmacien(q.length > 1000 ? q.substring(0, 1000) : q));
    await _demander(produits);
  }

  Future<void> reessayer(List<String> produits) async {
    if (_enCours || _bulles.isEmpty || _bulles.last is! BullePharmacien) return;
    await _demander(produits);
  }

  void nouvelle() {
    _generation++;
    _bulles.clear();
    _enCours = false;
    _echec = null;
    notifyListeners();
  }

  Future<void> _demander(List<String> produits) async {
    final gen = _generation;
    _enCours = true;
    _echec = null;
    notifyListeners();
    final tours = _bulles.length > maxTours ? _bulles.sublist(_bulles.length - maxTours) : _bulles;
    final messages = [
      for (final b in tours)
        switch (b) {
          BullePharmacien(:final texte) => {'role': 'pharmacien', 'texte': texte},
          BulleAxone(:final r) => {'role': 'axone', 'texte': r.resume},
        },
    ];
    try {
      final r = await _envoi(produits, messages);
      if (gen != _generation) return;
      _bulles.add(BulleAxone(r));
    } on ApiException catch (e) {
      if (gen != _generation) return;
      _echec = e.failure;
    }
    _enCours = false;
    notifyListeners();
  }
}
