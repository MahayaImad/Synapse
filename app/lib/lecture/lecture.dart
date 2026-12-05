/// Lecture d'une ordonnance : lignes de texte lues (avec leur cadre dans l'image) → lignes de prescription.
///
/// Les lignes à la même hauteur forment une rangée (produit à gauche, posologie à droite) ; une rangée où un nom de
/// la nomenclature est reconnu ouvre une prescription ; les rangées suivantes, proches et sans nom, sont sa
/// posologie ; ce qui précède le premier médicament (médecin, patient, date) est ignoré et n'est rien gardé.
library;

import 'dart:ui';

import 'index_nomenclature.dart';
import 'reconnaissance.dart';

/// Ligne rendue par la lecture de texte : texte et cadre en pixels de l'image.
class LigneTexte {
  const LigneTexte(this.texte, this.cadre);

  final String texte;
  final Rect cadre;
}

class LignePrescription {
  const LignePrescription({required this.reconnue, required this.posologie, required this.cadre});

  final LigneReconnue reconnue;

  /// Lignes de posologie telles que lues, jointes par « · » (vide si aucune).
  final String posologie;

  /// Zone de l'image : la ligne du médicament et sa posologie (découpage montré au pharmacien).
  final Rect cadre;
}

class _Rangee {
  _Rangee(LigneTexte l)
      : lignes = [l],
        cadre = l.cadre;

  final List<LigneTexte> lignes;
  Rect cadre;

  String get texte => ([...lignes]..sort((a, b) => a.cadre.left.compareTo(b.cadre.left))).map((l) => l.texte.trim()).join(' ');

  bool aLaMemeHauteur(Rect r) {
    final recouvrement = (cadre.bottom < r.bottom ? cadre.bottom : r.bottom) - (cadre.top > r.top ? cadre.top : r.top);
    final h = cadre.height < r.height ? cadre.height : r.height;
    return h > 0 && recouvrement > h * 0.5;
  }
}

const _maxLignesPosologie = 3;

List<LignePrescription> lireOrdonnance(List<LigneTexte> lignes, IndexNomenclature index) {
  final triees = [...lignes.where((l) => l.texte.trim().isNotEmpty)]..sort((a, b) => a.cadre.top.compareTo(b.cadre.top));
  final rangees = <_Rangee>[];
  for (final l in triees) {
    final r = rangees.where((r) => r.aLaMemeHauteur(l.cadre)).firstOrNull;
    if (r == null) {
      rangees.add(_Rangee(l));
    } else {
      r.lignes.add(l);
      r.cadre = r.cadre.expandToInclude(l.cadre);
    }
  }
  final hauteurs = [for (final r in rangees) r.cadre.height]..sort();
  final hauteur = hauteurs.isEmpty ? 0.0 : hauteurs[hauteurs.length ~/ 2];

  final sortie = <LignePrescription>[];
  for (var i = 0; i < rangees.length; i++) {
    final tete = rangees[i];
    final premiere = reconnaitre(tete.texte, index);
    if (premiere.statut == StatutLigne.incertaine) continue;
    // Posologie : rangées suivantes proches, sans nom de médicament
    final suite = <_Rangee>[];
    var bas = tete.cadre.bottom;
    for (var j = i + 1; j < rangees.length && suite.length < _maxLignesPosologie; j++) {
      final r = rangees[j];
      if (r.cadre.top - bas > hauteur * 1.5) break;
      if (reconnaitre(r.texte, index).statut != StatutLigne.incertaine) break;
      suite.add(r);
      bas = r.cadre.bottom;
    }
    final posologie = suite.map((r) => r.texte).join(' · ');
    var cadre = tete.cadre;
    for (final r in suite) {
      cadre = cadre.expandToInclude(r.cadre);
    }
    sortie.add(LignePrescription(
      reconnue: suite.isEmpty ? premiere : reconnaitre(tete.texte, index, suite: posologie),
      posologie: posologie,
      cadre: cadre,
    ));
    i += suite.length;
  }
  return sortie;
}
