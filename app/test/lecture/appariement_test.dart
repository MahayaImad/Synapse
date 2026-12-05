import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/lecture/appariement.dart';

void main() {
  final index = IndexNoms([
    NomConnu('DOLIPRANE', TypeNom.marque),
    NomConnu('AUGMENTIN', TypeNom.marque),
    NomConnu('CLAMOXYL', TypeNom.marque),
    NomConnu('AMOXICILLINE', TypeNom.dci),
    NomConnu('AMOXICILLINE ACIDE CLAVULANIQUE', TypeNom.dci),
    NomConnu('PARACETAMOL', TypeNom.dci),
    NomConnu('CETIRIZINE', TypeNom.dci),
    NomConnu('CETIRIZINE MYLAN', TypeNom.marque),
    NomConnu('IRIS', TypeNom.marque), // nom court : exact seulement
    NomConnu('SERC', TypeNom.marque),
    NomConnu('MATIN', TypeNom.marque), // homonyme d'un mot courant
    NomConnu('SMECTA FRAISE', TypeNom.marque),
    NomConnu('SMECTA ORANGE-VANILLE', TypeNom.marque),
  ]);

  Correspondance? lire(String ligne) => meilleurNom(ligne, index);

  test('nom exact, minuscules et accents ignorés', () {
    final c = lire('Doliprane 1000 mg cp')!;
    expect((c.nom.cle, c.exact, c.debut, c.fin), ('DOLIPRANE', true, 0, 1));
  });

  test('confusions de lecture des caractères imprimés', () {
    expect(lire('D0LIPRANE 1g')!.nom.cle, 'DOLIPRANE');
    expect(lire('AUGMENTlN 1g/125mg')!.nom.cle, 'AUGMENTIN');
    expect(lire('CIAMOXYL 500')!.nom.cle, 'CLAMOXYL');
    expect(lire('D0LIPRANE')!.exact, isFalse);
  });

  test('une lettre fausse sur un nom long : trouvé, non exact', () {
    final c = lire('CLAMOXIL 1g')!;
    expect((c.nom.cle, c.exact), ('CLAMOXYL', false));
    expect(c.score, lessThan(1));
  });

  test('trop de différences : rien', () {
    expect(lire('CLOMAXIL 1g'), isNull);
    expect(lire('Docteur Benali, médecin généraliste'), isNull);
  });

  test('nom de plusieurs mots : la correspondance la plus longue gagne', () {
    final c = lire('Amoxicilline / acide clavulanique 1g/125mg')!;
    expect((c.nom.cle, c.nom.type, c.fin - c.debut), ('AMOXICILLINE ACIDE CLAVULANIQUE', TypeNom.dci, 3));
    expect(lire('Cétirizine Mylan 10 mg')!.nom.type, TypeNom.marque);
    expect(lire('Cétirizine 10 mg')!.nom.type, TypeNom.dci);
  });

  test('DCI composée écrite dans l\'autre ordre', () {
    expect(lire('acide clavulanique + amoxicilline')!.nom.cle, 'AMOXICILLINE ACIDE CLAVULANIQUE');
  });

  test('nom court : exact seulement, et seulement avec un dosage ou une forme sur la ligne', () {
    expect(lire('SERC 24 mg cp')!.nom.cle, 'SERC');
    expect(lire('Iris'), isNull);
    expect(lire('SERK 24 mg'), isNull);
  });

  test('mots courants de l\'ordonnance jamais pris pour un nom', () {
    expect(lire('1 cp matin et soir'), isNull);
  });

  test('abréviation courante développée', () {
    final c = lire('Amox 500 mg gél')!;
    expect((c.nom.cle, c.exact), ('AMOXICILLINE', false));
  });

  test('début d\'une marque de plusieurs mots (« Smecta » pour « SMECTA FRAISE ») : trouvé, non exact', () {
    final toutes = correspondances('Smecta 1 sachet 3 fois par jour', index);
    expect([for (final c in toutes) c.nom.cle], containsAll(['SMECTA FRAISE', 'SMECTA ORANGE VANILLE']));
    expect(toutes.first.exact, isFalse);
    expect(toutes.first.score, lessThan(0.95));
  });

  test('distance avec confusions', () {
    expect(cleLecture('CL0MI'), cleLecture('DOMI'));
    expect(distance('ABCDEF', 'ABXDEF', 2), 1);
    expect(distance('ABCDEF', 'XXXDEF', 2), greaterThan(2));
  });
}
