import 'package:flutter/foundation.dart';

import 'analyse.dart';
import 'api_client.dart';
import 'conseils.dart';
import 'effets.dart';
import 'product.dart';

enum AjoutResultat { ajoute, dejaPresent, complete }

/// État de l'analyse des interactions de l'ordonnance en cours.
sealed class EtatAnalyse {
  const EtatAnalyse();
}

/// Moins de 2 produits : rien à analyser.
class AnalyseInactive extends EtatAnalyse {
  const AnalyseInactive();
}

class AnalyseEnCours extends EtatAnalyse {
  const AnalyseEnCours();
}

class AnalyseTerminee extends EtatAnalyse {
  const AnalyseTerminee(this.resultat);

  final ResultatAnalyse resultat;
}

class AnalyseEchec extends EtatAnalyse {
  const AnalyseEchec(this.echec);

  final ApiFailure echec;
}

/// État des effets indésirables de l'ordonnance en cours, chargés seulement quand l'onglet est ouvert.
sealed class EtatEffets {
  const EtatEffets();
}

/// Ordonnance vide, ou onglet jamais ouvert.
class EffetsAttente extends EtatEffets {
  const EffetsAttente();
}

class EffetsEnCours extends EtatEffets {
  const EffetsEnCours();
}

class EffetsTermines extends EtatEffets {
  const EffetsTermines(this.resultat);

  final ResultatEffets resultat;
}

class EffetsEchec extends EtatEffets {
  const EffetsEchec(this.echec);

  final ApiFailure echec;
}

/// État d'un contenu d'onglet chargé à la demande (conseils) : rien tant que l'onglet n'a pas été ouvert, puis tenu
/// à jour à chaque changement de l'ordonnance.
sealed class EtatChargement<T> {
  const EtatChargement();
}

class ChargementAttente<T> extends EtatChargement<T> {
  const ChargementAttente();
}

class ChargementEnCours<T> extends EtatChargement<T> {
  const ChargementEnCours();
}

class ChargementTermine<T> extends EtatChargement<T> {
  const ChargementTermine(this.resultat);

  final T resultat;
}

class ChargementEchec<T> extends EtatChargement<T> {
  const ChargementEchec(this.echec);

  final ApiFailure echec;
}

class _Suivi<T> {
  _Suivi(this.charger);

  final Future<T> Function(List<String> ids)? charger;
  EtatChargement<T> etat = ChargementAttente<T>();
  int demande = 0;
  bool suivi = false;
}

/// Produit retiré, gardé pour « Annuler ».
class Retrait {
  const Retrait._(this.produit, this.position);

  final Product produit;
  final int position;
}

/// Ordonnance en cours, en mémoire seulement : jamais écrite sur le téléphone (aucune donnée patient).
/// Seuls les identifiants des produits partent vers le serveur ; l'analyse est relancée à chaque changement.
class Ordonnance extends ChangeNotifier {
  Ordonnance(this._analyser,
      {Future<ResultatEffets> Function(List<String> ids)? effets,
      Future<ResultatConseils> Function(List<String> ids)? conseils})
      : _chargerEffets = effets,
        _conseils = _Suivi(conseils);

  static const maximum = 30;

  final Future<ResultatAnalyse> Function(List<String> ids) _analyser;
  final Future<ResultatEffets> Function(List<String> ids)? _chargerEffets;
  final _Suivi<ResultatConseils> _conseils;
  final _produits = <Product>[];
  EtatAnalyse _analyse = const AnalyseInactive();

  /// Numéro de la dernière demande : une réponse plus ancienne est ignorée.
  int _demande = 0;
  bool _ferme = false;

  final _prisEnCompte = <String>{};

  EtatEffets _effets = const EffetsAttente();
  int _demandeEffets = 0;

  /// Vrai dès que l'onglet des effets a été ouvert : ils sont alors relancés à chaque changement.
  bool _effetsSuivis = false;

  List<Product> get produits => List.unmodifiable(_produits);

  /// Alertes cochées « J'ai pris en compte » (clés [Alerte.cle]) ; en mémoire, effacées par « vider ».
  Set<String> get prisEnCompte => Set.unmodifiable(_prisEnCompte);

  bool estPrisEnCompte(Alerte a) => _prisEnCompte.contains(a.cle);

  void basculerPrisEnCompte(Alerte a) {
    if (!_prisEnCompte.remove(a.cle)) _prisEnCompte.add(a.cle);
    notifyListeners();
  }

  EtatAnalyse get analyse => _analyse;

  EtatEffets get effets => _effets;

  EtatChargement<ResultatConseils> get conseils => _conseils.etat;

  /// Onglet des conseils ouvert : les charge s'ils ne sont ni à jour ni en cours, puis les tient à jour.
  void suivreConseils() => _suivre(_conseils);

  /// Relance le chargement des conseils (bouton « Réessayer »).
  void rechargerConseils() {
    _lancerSuivi(_conseils);
    notifyListeners();
  }

  void _suivre<T>(_Suivi<T> s) {
    if (s.charger == null) return;
    s.suivi = true;
    if (s.etat is ChargementAttente<T> && _produits.isNotEmpty) {
      _lancerSuivi(s);
      notifyListeners();
    }
  }

  void _lancerSuivi<T>(_Suivi<T> s) {
    final n = ++s.demande;
    final charger = s.charger;
    if (charger == null || !s.suivi || _produits.isEmpty) {
      s.etat = ChargementAttente<T>();
      return;
    }
    s.etat = ChargementEnCours<T>();
    _attendreSuivi(s, n, charger, [for (final p in _produits) p.id]);
  }

  Future<void> _attendreSuivi<T>(_Suivi<T> s, int n, Future<T> Function(List<String>) charger, List<String> ids) async {
    EtatChargement<T> etat;
    try {
      etat = ChargementTermine<T>(await charger(ids));
    } on ApiException catch (e) {
      etat = ChargementEchec<T>(e.failure);
    } catch (_) {
      etat = ChargementEchec<T>(ApiFailure.invalidResponse);
    }
    if (_ferme || n != s.demande) return;
    s.etat = etat;
    notifyListeners();
  }

  /// Onglet des effets ouvert : charge les effets s'ils ne sont ni à jour ni en cours, puis les tient à jour.
  void suivreEffets() {
    if (_chargerEffets == null) return;
    _effetsSuivis = true;
    if (_effets is EffetsAttente && _produits.isNotEmpty) rechargerEffets();
  }

  /// Relance le chargement des effets (bouton « Réessayer »).
  void rechargerEffets() {
    _lancerEffets();
    notifyListeners();
  }

  bool contient(String id) => _produits.any((p) => p.id == id);

  AjoutResultat ajouter(Product p) {
    if (contient(p.id)) return AjoutResultat.dejaPresent;
    if (_produits.length >= maximum) return AjoutResultat.complete;
    _produits.add(p);
    _changement();
    return AjoutResultat.ajoute;
  }

  Retrait? retirer(String id) {
    final i = _produits.indexWhere((p) => p.id == id);
    if (i < 0) return null;
    final r = Retrait._(_produits.removeAt(i), i);
    _changement();
    return r;
  }

  void annuler(Retrait r) {
    if (contient(r.produit.id) || _produits.length >= maximum) return;
    _produits.insert(r.position.clamp(0, _produits.length), r.produit);
    _changement();
  }

  void vider() {
    if (_produits.isEmpty) return;
    _produits.clear();
    _prisEnCompte.clear();
    _changement();
  }

  /// Relance l'analyse de la liste actuelle (bouton « Réessayer »).
  void reanalyser() {
    _lancer();
    notifyListeners();
  }

  void _changement() {
    _lancer();
    _lancerEffets();
    _lancerSuivi(_conseils);
    notifyListeners();
  }

  void _lancer() {
    final n = ++_demande;
    if (_produits.length < 2) {
      _analyse = const AnalyseInactive();
      return;
    }
    _analyse = const AnalyseEnCours();
    _attendre(n, [for (final p in _produits) p.id]);
  }

  void _lancerEffets() {
    final n = ++_demandeEffets;
    final charger = _chargerEffets;
    if (charger == null || !_effetsSuivis || _produits.isEmpty) {
      _effets = const EffetsAttente();
      return;
    }
    _effets = const EffetsEnCours();
    _attendreEffets(n, charger, [for (final p in _produits) p.id]);
  }

  Future<void> _attendreEffets(int n, Future<ResultatEffets> Function(List<String>) charger, List<String> ids) async {
    EtatEffets etat;
    try {
      etat = EffetsTermines(await charger(ids));
    } on ApiException catch (e) {
      etat = EffetsEchec(e.failure);
    } catch (_) {
      etat = const EffetsEchec(ApiFailure.invalidResponse);
    }
    if (_ferme || n != _demandeEffets) return;
    _effets = etat;
    notifyListeners();
  }

  Future<void> _attendre(int n, List<String> ids) async {
    EtatAnalyse etat;
    try {
      etat = AnalyseTerminee(await _analyser(ids));
    } on ApiException catch (e) {
      etat = AnalyseEchec(e.failure);
    } catch (_) {
      etat = const AnalyseEchec(ApiFailure.invalidResponse);
    }
    if (_ferme || n != _demande) return;
    _analyse = etat;
    notifyListeners();
  }

  @override
  void dispose() {
    _ferme = true;
    super.dispose();
  }
}
