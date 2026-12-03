import 'package:flutter/foundation.dart';

import 'analyse.dart';
import 'api_client.dart';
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

/// Produit retiré, gardé pour « Annuler ».
class Retrait {
  const Retrait._(this.produit, this.position);

  final Product produit;
  final int position;
}

/// Ordonnance en cours, en mémoire seulement : jamais écrite sur le téléphone (aucune donnée patient).
/// Seuls les identifiants des produits partent vers le serveur ; l'analyse est relancée à chaque changement.
class Ordonnance extends ChangeNotifier {
  Ordonnance(this._analyser);

  static const maximum = 30;

  final Future<ResultatAnalyse> Function(List<String> ids) _analyser;
  final _produits = <Product>[];
  EtatAnalyse _analyse = const AnalyseInactive();

  /// Numéro de la dernière demande : une réponse plus ancienne est ignorée.
  int _demande = 0;
  bool _ferme = false;

  final _prisEnCompte = <String>{};

  List<Product> get produits => List.unmodifiable(_produits);

  /// Alertes cochées « J'ai pris en compte » (clés [Alerte.cle]) ; en mémoire, effacées par « vider ».
  Set<String> get prisEnCompte => Set.unmodifiable(_prisEnCompte);

  bool estPrisEnCompte(Alerte a) => _prisEnCompte.contains(a.cle);

  void basculerPrisEnCompte(Alerte a) {
    if (!_prisEnCompte.remove(a.cle)) _prisEnCompte.add(a.cle);
    notifyListeners();
  }

  EtatAnalyse get analyse => _analyse;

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
