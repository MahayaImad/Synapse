/// Normalisation des lignes d'ordonnance et des libellés de la nomenclature (règles, aucun modèle) :
/// familles de formes, quantités (1 g = 1000 mg), clé de nom.
library;

import '../data/text.dart';

/// Famille de forme : regroupe les 1 338 libellés de la nomenclature et les abréviations des médecins.
enum FamilleForme { comprime, gelule, buvable, sachet, suppositoire, injectable, collyre, cutane, nasal, inhalation, ovule, autre }

/// Mots (débuts de mots) qui désignent une famille, par ordre de priorité : « poudre pour solution buvable en
/// sachet » est un sachet, « solution injectable et buvable » un injectable, « poudre pour inhalation en gélules »
/// une inhalation.
const _regles = <(FamilleForme, List<String>)>[
  (FamilleForme.injectable, ['INJ', 'PERF', 'SERING', 'SOLVANT', 'LYOPH', 'STYLO']),
  (FamilleForme.inhalation, ['INHAL', 'AEROSOL', 'BOUFFEE', 'GAZ', 'NEBULIS']),
  (FamilleForme.collyre, ['COLLY', 'OPHT']),
  (FamilleForme.nasal, ['NASAL']),
  (FamilleForme.suppositoire, ['SUPPO']),
  (FamilleForme.ovule, ['OVULE']),
  (FamilleForme.sachet, ['SACH']),
  (FamilleForme.cutane, ['CREME', 'POMMADE', 'PDE', 'DERM', 'PATCH', 'EXTERNE', 'APPLI', 'LOTION', 'SHAMP', 'EMULSION']),
  (FamilleForme.buvable, ['BUV', 'SIROP', 'SP', 'SUSP', 'GTTE', 'GOUTTES BUV', 'CUILL', 'MES']),
  (FamilleForme.gelule, ['GELULE', 'GELLULE', 'GLES', 'CAPS', 'GELU']),
  (FamilleForme.comprime, ['COMP', 'COMRP', 'CP', 'CPR', 'CPS', 'DRG', 'DRAGE', 'COMPRIM']),
];

const _motsEntiers = {'SP', 'CP', 'CPR', 'CPS', 'MES', 'PDE', 'DRG', 'GAZ'};

List<String> _mots(String s) => cleNom(s).split(' ').where((m) => m.isNotEmpty).toList();

bool _contient(List<String> mots, String cle) {
  if (cle.contains(' ')) return mots.join(' ').contains(cle);
  // Abréviations ambiguës (SP, CP, MES…) : mot entier ; sinon début de mot
  return _motsEntiers.contains(cle) ? mots.contains(cle) : mots.any((m) => m.startsWith(cle));
}

/// Famille d'un libellé de forme de la nomenclature ; [FamilleForme.autre] si aucun mot connu.
FamilleForme familleDeForme(String libelle) {
  final mots = _mots(libelle);
  for (final (famille, cles) in _regles) {
    if (cles.any((c) => _contient(mots, c))) return famille;
  }
  // « GEL DERMIQUE » est attrapé par DERM ; « GEL » seul dans la nomenclature désigne un gel cutané
  if (mots.contains('GEL')) return FamilleForme.cutane;
  return FamilleForme.autre;
}

/// Familles de formes écrites sur une ligne d'ordonnance (forme ou unité de prise). « Gel », « goutte » et
/// « ampoule » seuls sont ambigus et ne désignent rien.
Set<FamilleForme> formesDansTexte(String texte) {
  final mots = _mots(texte);
  return {
    for (final (famille, cles) in _regles)
      if (cles.any((c) => _contient(mots, c))) famille,
    // « gél » avec accent abrège « gélule » ; « gel » sans accent reste ambigu
    if (_gelAccent.hasMatch(texte)) FamilleForme.gelule,
  };
}

final _gelAccent = RegExp(r'\b[gG][éÉ][lL]\b');

/// La forme d'un produit correspond-elle aux formes écrites ? Une poudre ou des granulés buvables sont présentés
/// en sachets sans que la nomenclature l'écrive (« KARDEGIC 75 MG POUDRE POUR SOLUTION BUVABLE ») : « sachet »
/// les accepte.
bool formeCompatible(Set<FamilleForme> ecrites, String formeProduit) {
  final famille = familleDeForme(formeProduit);
  if (ecrites.contains(famille)) return true;
  if (ecrites.contains(FamilleForme.sachet) && famille == FamilleForme.buvable) {
    final mots = _mots(formeProduit);
    return mots.any((m) => m.startsWith('POUDRE') || m.startsWith('PDRE') || m.startsWith('GRANUL'));
  }
  return false;
}

/// Quantité normalisée : masses en mg, sinon l'unité telle quelle (UI, ML, %).
class Quantite {
  const Quantite(this.valeur, this.unite);

  final double valeur;
  final String unite;

  @override
  bool operator ==(Object other) =>
      other is Quantite && other.unite == unite && (other.valeur - valeur).abs() <= valeur.abs() * 1e-6;

  @override
  int get hashCode => Object.hash(unite, (valeur * 1000).round());

  @override
  String toString() => '$valeur $unite';
}

// Nombre (milliers séparés par des espaces : « 200 000 »), puis unité non suivie d'une lettre (« 500 gél » : pas G)
final _quantite = RegExp(r'(\d{1,3}(?: \d{3})+|\d+(?:[.,]\d+)?)\s*(MCG|ΜG|µG|UG|MG|GRS?|G|U\.?I\.?|ML|%)(?![A-Z])');

const _facteurs = {'MCG': 0.001, 'ΜG': 0.001, 'µG': 0.001, 'UG': 0.001, 'MG': 1.0, 'G': 1000.0, 'GR': 1000.0, 'GRS': 1000.0};

/// Quantités avec unité, dans l'ordre du texte. Un nombre sans unité n'est pas une quantité.
List<Quantite> quantites(String texte) {
  final t = upper(stripAccents(texte)); // « gél » devient « GEL » (pas une unité) ; « µ » devient « Μ »
  return [
    for (final m in _quantite.allMatches(t))
      () {
        final v = double.parse(m.group(1)!.replaceAll(' ', '').replaceAll(',', '.'));
        final u = m.group(2)!.replaceAll('.', '');
        final f = _facteurs[u];
        if (f != null) return Quantite(v * f, 'MG');
        return Quantite(v, u);
      }(),
  ];
}

/// Même dosage : mêmes quantités de principe actif (masses et UI), dans le même ordre ; les volumes et % sont
/// ignorés s'ils manquent d'un côté (« 250 mg » écrit pour « 250MG/5ML »).
bool memeDosage(List<Quantite> a, List<Quantite> b) {
  List<Quantite> actifs(List<Quantite> q) => [for (final x in q) if (x.unite == 'MG' || x.unite == 'UI') x];
  final x = actifs(a), y = actifs(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

final _nonAlnum = RegExp(r'[^A-Z0-9]+');

/// Tri stable (comme Python) : à égalité, l'ordre d'origine. La parité avec le backend en dépend.
List<T> triStable<T>(Iterable<T> elements, int Function(T a, T b) comparer) {
  final indexes = [...elements.indexed]..sort((a, b) {
      final c = comparer(a.$2, b.$2);
      return c != 0 ? c : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in indexes) e];
}

/// Clé de comparaison d'un nom : majuscules, sans accents, ponctuation remplacée par des espaces.
String cleNom(String s) => upper(stripAccents(s)).replaceAll(_nonAlnum, ' ').trim();
