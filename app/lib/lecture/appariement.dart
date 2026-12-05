/// Reconnaissance d'un nom de la nomenclature (marque ou DCI) dans une ligne de texte lue (règles, aucun modèle).
///
/// Les deux côtés sont comparés sur une « clé de lecture » où les caractères que la lecture confond sont
/// fusionnés (O/0, I/l/1, S/5, B/8, rn/m, vv/w, cl/d) ; quelques différences restent tolérées selon la longueur du
/// nom. Les noms courts (4 lettres au plus) ne sont acceptés qu'exacts et avec un dosage ou une forme sur la ligne.
library;

import 'normalisation.dart';

enum TypeNom { marque, dci }

class NomConnu {
  NomConnu(this.affiche, this.type)
      : cle = cleNom(affiche),
        lecture = cleLecture(cleNom(affiche));

  final String affiche;
  final TypeNom type;

  /// Majuscules sans accents ni ponctuation (« AMOXICILLINE ACIDE CLAVULANIQUE »).
  final String cle;

  /// Clé où les caractères confondus à la lecture sont fusionnés.
  final String lecture;

  int get nbMots => cle.split(' ').length;
  int get longueur => cle.replaceAll(' ', '').length;

  /// Mots triés : une association écrite dans un autre ordre (« acide clavulanique + amoxicilline »).
  String get motsTries => (cle.split(' ')..sort()).join(' ');
}

class Correspondance {
  const Correspondance(this.nom, this.debut, this.fin, this.score, {required this.exact});

  final NomConnu nom;

  /// Mots de la ligne couverts : [debut, fin).
  final int debut;
  final int fin;

  /// 1 = identique ; 0,95 = identique à une confusion de lecture près ; moins = lettres différentes ou abréviation.
  final double score;
  final bool exact;

  int get nbMots => fin - debut;

  @override
  String toString() => '${nom.cle} ($score${exact ? ', exact' : ''})';
}

/// Abréviations courantes des ordonnances → nom complet (seulement si ce nom existe dans l'index).
const abreviations = {
  'AMOX': 'AMOXICILLINE',
  'AMOXI': 'AMOXICILLINE',
  'PARACET': 'PARACETAMOL',
  'AUGM': 'AUGMENTIN',
  'DOLI': 'DOLIPRANE',
  'IBU': 'IBUPROFENE',
  'METRO': 'METRONIDAZOLE',
  'CIPRO': 'CIPROFLOXACINE',
};

/// Mots des ordonnances qui ne désignent jamais un médicament à eux seuls.
const motsCourants = {
  'MATIN', 'MIDI', 'SOIR', 'NUIT', 'JOUR', 'JOURS', 'FOIS', 'PAR', 'PENDANT', 'DURANT', 'AVANT', 'APRES', 'REPAS',
  'ET', 'OU', 'LE', 'LA', 'LES', 'DE', 'DU', 'DES', 'AU', 'AUX', 'EN', 'UN', 'UNE', 'SI', 'BESOIN', 'CAS',
  'COMPRIME', 'COMPRIMES', 'GELULE', 'GELULES', 'SACHET', 'SACHETS', 'CUILLERE', 'CUILLERES', 'MESURE', 'GOUTTE',
  'GOUTTES', 'AMPOULE', 'AMPOULES', 'SUPPOSITOIRE', 'SIROP', 'BOITE', 'BOITES', 'FLACON', 'TUBE', 'QSP', 'MOIS',
  'SEMAINE', 'SEMAINES', 'ANS', 'AGE', 'POIDS', 'KG', 'DOCTEUR', 'DR', 'MEDECIN', 'PATIENT', 'PATIENTE', 'NOM',
  'PRENOM', 'DATE', 'ORDONNANCE', 'ADRESSE', 'TEL', 'MME', 'MLLE', 'MR', 'ENFANT', 'RENOUVELER', 'PRISE', 'PRISES',
};

const _confusions = [('0', 'O'), ('1', 'I'), ('L', 'I'), ('|', 'I'), ('5', 'S'), ('8', 'B')];
const _confusionsDoubles = [('RN', 'M'), ('VV', 'W'), ('CI', 'D')];

/// Clé de lecture : caractères confondus fusionnés, espaces retirés.
String cleLecture(String cle) {
  var s = cle.replaceAll(' ', '');
  for (final (a, b) in _confusions) {
    s = s.replaceAll(a, b);
  }
  for (final (a, b) in _confusionsDoubles) {
    s = s.replaceAll(a, b);
  }
  return s;
}

/// Distance d'édition (insertion, suppression, substitution, inversion de deux lettres), arrêtée au-delà de [max].
int distance(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prec2 = List<int>.filled(b.length + 1, 0);
  var prec = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    final cour = List<int>.filled(b.length + 1, 0)..[0] = i;
    var mini = cour[0];
    for (var j = 1; j <= b.length; j++) {
      final cout = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      var v = [prec[j] + 1, cour[j - 1] + 1, prec[j - 1] + cout].reduce((x, y) => x < y ? x : y);
      if (i > 1 && j > 1 && a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) && a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        v = v < prec2[j - 2] + 1 ? v : prec2[j - 2] + 1;
      }
      cour[j] = v;
      if (v < mini) mini = v;
    }
    if (mini > max) return max + 1;
    prec2 = prec;
    prec = cour;
  }
  return prec[b.length];
}

/// Différences tolérées selon la longueur du nom (en lettres).
int toleranceDe(int longueur) => longueur <= 4 ? 0 : longueur <= 7 ? 1 : 2;

/// Noms connus, rangés pour une recherche rapide : clé exacte, mots triés, et par (première lettre, longueur).
class IndexNoms {
  IndexNoms(Iterable<NomConnu> noms) {
    final vus = <(String, TypeNom)>{};
    for (final n in noms) {
      if (n.cle.isEmpty || !vus.add((n.cle, n.type))) continue;
      tous.add(n);
      (_parCle[n.cle] ??= []).add(n);
      if (n.nbMots > 1) {
        (_parMotsTries[n.motsTries] ??= []).add(n);
        final mots = n.cle.split(' ');
        for (var k = 1; k < mots.length; k++) {
          (_parDebutDeNom[mots.take(k).join(' ')] ??= []).add(n);
        }
      }
      if (n.lecture.isNotEmpty) (_parDebut['${n.lecture[0]}${n.lecture.length}'] ??= []).add(n);
    }
  }

  final tous = <NomConnu>[];
  final _parCle = <String, List<NomConnu>>{};
  final _parMotsTries = <String, List<NomConnu>>{};
  final _parDebut = <String, List<NomConnu>>{};
  final _parDebutDeNom = <String, List<NomConnu>>{};

  List<NomConnu> exacts(String cle) => _parCle[cle] ?? const [];
  List<NomConnu> dansUnAutreOrdre(String motsTries) => _parMotsTries[motsTries] ?? const [];

  /// Noms de plusieurs mots qui commencent par ces mots entiers (« SMECTA » → « SMECTA FRAISE »).
  List<NomConnu> commencantPar(String mots) => _parDebutDeNom[mots] ?? const [];

  /// Noms dont la clé de lecture commence par la même lettre, de longueur proche.
  Iterable<NomConnu> proches(String lecture, int tolerance) sync* {
    if (lecture.isEmpty) return;
    for (var l = lecture.length - tolerance; l <= lecture.length + tolerance; l++) {
      yield* _parDebut['${lecture[0]}$l'] ?? const [];
    }
  }
}

const _maxMotsNom = 5;
final _chiffres = RegExp(r'^\d+$');

/// Toutes les correspondances de la ligne, de la meilleure à la moins bonne (une par nom).
List<Correspondance> correspondances(String ligne, IndexNoms index) {
  final mots = cleNom(ligne).split(' ').where((m) => m.isNotEmpty).toList();
  final contexte = quantites(ligne).isNotEmpty || formesDansTexte(ligne).isNotEmpty;
  final trouvees = <(String, TypeNom), Correspondance>{};

  void garder(Correspondance c) {
    final k = (c.nom.cle, c.nom.type);
    final avant = trouvees[k];
    if (avant == null || _rang(c) > _rang(avant)) trouvees[k] = c;
  }

  for (var i = 0; i < mots.length; i++) {
    if (_chiffres.hasMatch(mots[i])) continue; // un nom ne commence jamais par un nombre
    for (var n = 1; n <= _maxMotsNom && i + n <= mots.length; n++) {
      final fenetre = mots.sublist(i, i + n);
      if (n == 1 && motsCourants.contains(fenetre.single)) continue;
      final cle = fenetre.join(' ');
      for (final nom in index.exacts(cle)) {
        if (nom.longueur <= 4 && !contexte) continue;
        garder(Correspondance(nom, i, i + n, 1, exact: true));
      }
      if (n > 1) {
        final tries = ([for (final m in fenetre) if (m != 'ET' && m != 'PLUS') m]..sort()).join(' ');
        for (final nom in index.dansUnAutreOrdre(tries)) {
          garder(Correspondance(nom, i, i + n, 0.97, exact: false));
        }
      }
      // Début d'une marque de plusieurs mots : la suite (arôme, laboratoire, « enfants »…) n'est pas écrite
      if (cle.replaceAll(' ', '').length >= 5) {
        for (final nom in index.commencantPar(cle)) {
          if (nom.type == TypeNom.marque) garder(Correspondance(nom, i, i + n, 0.9, exact: false));
        }
      }
      if (n == 1) {
        final complet = abreviations[cle];
        if (complet != null) {
          for (final nom in index.exacts(complet)) {
            garder(Correspondance(nom, i, i + 1, 0.8, exact: false));
          }
        }
      }
      final lecture = cleLecture(cle);
      final tol = toleranceDe(lecture.length);
      if (tol == 0 && lecture.length <= 4) continue;
      for (final nom in index.proches(lecture, tol)) {
        if (nom.longueur <= 4 || nom.cle == cle) continue;
        final d = nom.lecture == lecture ? 0 : distance(lecture, nom.lecture, toleranceDe(nom.lecture.length));
        if (d > toleranceDe(nom.lecture.length)) continue;
        final score = d == 0 ? 0.95 : 1 - d / nom.lecture.length;
        garder(Correspondance(nom, i, i + n, score, exact: false));
      }
    }
  }
  return trouvees.values.toList()..sort((a, b) => _rang(b).compareTo(_rang(a)));
}

/// Score de classement : la ressemblance, puis la longueur couverte (« CETIRIZINE MYLAN » avant « CETIRIZINE »).
double _rang(Correspondance c) => c.score + 0.02 * (c.nbMots - 1);

/// Meilleure correspondance de la ligne, ou null.
Correspondance? meilleurNom(String ligne, IndexNoms index) {
  final toutes = correspondances(ligne, index);
  return toutes.isEmpty ? null : toutes.first;
}
