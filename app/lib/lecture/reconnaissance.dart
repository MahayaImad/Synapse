/// Une ligne d'ordonnance lue → nom reconnu (marque ou DCI), propositions filtrées par dosage et forme, statut.
/// Règles fixes, aucun modèle ; en cas de doute, « à confirmer » ou « incertaine », jamais un choix.
library;

import '../data/product.dart';
import 'appariement.dart';
import 'index_nomenclature.dart';
import 'normalisation.dart';

enum StatutLigne {
  /// Proposition unique et sûre : le pharmacien confirme d'un geste.
  identifiee,

  /// Nom reconnu avec un doute (lettre différente, dosage absent ou incohérent, nom ambigu) : il choisit.
  aConfirmer,

  /// Aucun nom de la nomenclature reconnu : recherche manuelle.
  incertaine,
}

/// Ce que le pharmacien peut retenir : une présentation d'une marque, ou un groupe d'équivalents (DCI : même code
/// DCI, même dosage, même famille de forme). Produits en vigueur d'abord, retirés en dernier.
class Proposition {
  const Proposition(this.type, this.nom, this.produits);

  final TypeNom type;
  final String nom;
  final List<Product> produits;

  String get dosage => produits.first.dosage;
  String get forme => produits.first.forme;
}

class LigneReconnue {
  const LigneReconnue({required this.texte, required this.statut, this.nom, this.propositions = const [],
      this.dosageIncoherent = false, this.formeIncoherente = false});

  final String texte;
  final StatutLigne statut;
  final Correspondance? nom;
  final List<Proposition> propositions;

  /// Dosage écrit absent des présentations du nom reconnu (erreur de lecture ou de prescription).
  final bool dosageIncoherent;
  final bool formeIncoherente;

  TypeNom? get type => nom?.nom.type;

  /// Produit exact, seulement pour une marque identifiée ; une DCI laisse toujours le choix au pharmacien.
  Product? get produit =>
      statut == StatutLigne.identifiee && type == TypeNom.marque ? propositions.first.produits.first : null;
}

const _maxPropositions = 8;
final _nombre = RegExp(r'^\d+(?:[.,]\d+)?$');

/// Quantités actives écrites avec leur unité.
List<Quantite> _dosageEcrit(String texte) => [for (final x in quantites(texte)) if (x.unite == 'MG' || x.unite == 'UI') x];

/// Nombre nu juste après le nom (« Doliprane 1000 », « Amlor 5 ») : indice de dosage en mg, sauf s'il compte des
/// prises (« Amoxil 1 gélule »). Indice seulement : il départage mais ne rend jamais la ligne incohérente.
Quantite? _nombreApresNom(String texte, Correspondance c) {
  final mots = cleNom(texte).split(' ').where((m) => m.isNotEmpty).toList();
  if (c.fin >= mots.length || !_nombre.hasMatch(mots[c.fin])) return null;
  final suite = c.fin + 1 < mots.length ? mots[c.fin + 1] : '';
  if (formesDansTexte(suite).isNotEmpty || {'FOIS', 'X', 'PAR', 'DOSE', 'DOSES', 'PRISE', 'PRISES'}.contains(suite)) {
    return null;
  }
  return Quantite(double.parse(mots[c.fin]), 'MG');
}

List<Product> _trier(List<Product> ps) => triStable(ps, (a, b) => a.statut.rank.compareTo(b.statut.rank));

/// Présentations (marque) ou groupes (DCI) du nom, filtrés par le dosage et la forme écrits.
({List<Proposition> propositions, bool dosageIncoherent, bool formeIncoherente}) _propositions(
    String texte, Correspondance c, IndexNomenclature index, String suite) {
  final produits = index.produits(c.nom);
  final groupes = <String, List<Product>>{};
  for (final p in produits) {
    final cle = c.nom.type == TypeNom.marque
        ? '${cleDosage(p.dosage)}|${cleNom(p.forme)}'
        : '${p.codeDci}|${cleDosage(p.dosage)}|${familleDeForme(p.forme).name}';
    (groupes[cle] ??= []).add(p);
  }
  var liste = [for (final g in groupes.values) Proposition(c.nom.type, c.nom.affiche, _trier(g))];

  var dosageIncoherent = false, formeIncoherente = false;
  final dosage = _dosageEcrit(texte);
  if (dosage.isNotEmpty) {
    final ok = [for (final p in liste) if (memeDosage(quantites(p.dosage), dosage)) p];
    ok.isEmpty ? dosageIncoherent = true : liste = ok;
  } else if (_nombreApresNom(texte, c) case final n?) {
    final ok = [for (final p in liste) if (memeDosage(quantites(p.dosage), [n])) p];
    if (ok.isNotEmpty) liste = ok;
  }
  // La forme peut être écrite dans la posologie (« 5 ml de sirop », « 1 sachet ») ; le dosage, sur la ligne du nom
  final formes = formesDansTexte('$texte $suite');
  if (formes.isNotEmpty) {
    final ok = [for (final p in liste) if (formeCompatible(formes, p.forme)) p];
    ok.isEmpty ? formeIncoherente = true : liste = ok;
  }
  // Présentations en vigueur d'abord
  liste = triStable(liste, (a, b) => a.produits.first.statut.rank.compareTo(b.produits.first.statut.rank));
  return (propositions: liste, dosageIncoherent: dosageIncoherent, formeIncoherente: formeIncoherente);
}

bool _contenu(Correspondance petit, Correspondance grand) =>
    petit.debut >= grand.debut && petit.fin <= grand.fin && petit.nbMots < grand.nbMots;

/// [suite] : posologie lue sous la ligne, qui peut préciser la forme.
LigneReconnue reconnaitre(String texte, IndexNomenclature index, {String suite = ''}) {
  final toutes = correspondances(texte, index.noms);
  if (toutes.isEmpty) return LigneReconnue(texte: texte, statut: StatutLigne.incertaine);
  final meilleure = toutes.first;
  // Un autre nom presque aussi ressemblant, qui n'est pas une partie du meilleur : ambigu
  final rivales = [
    for (final c in toutes.skip(1))
      if (c.nom.cle != meilleure.nom.cle && !_contenu(c, meilleure) && meilleure.score - c.score < 0.03) c,
  ];
  final r = _propositions(texte, meilleure, index, suite);
  final propositions = [
    ...r.propositions,
    for (final c in rivales) ..._propositions(texte, c, index, suite).propositions,
  ].take(_maxPropositions).toList();
  final sure = meilleure.score >= 0.95 && rivales.isEmpty && !r.dosageIncoherent && !r.formeIncoherente;
  return LigneReconnue(
    texte: texte,
    statut: sure && r.propositions.length == 1 ? StatutLigne.identifiee : StatutLigne.aConfirmer,
    nom: meilleure,
    propositions: propositions,
    dosageIncoherent: r.dosageIncoherent,
    formeIncoherente: r.formeIncoherente,
  );
}
