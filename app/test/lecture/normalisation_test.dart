import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/lecture/normalisation.dart';

void main() {
  group('familles de formes (libellés de la nomenclature)', () {
    for (final (libelle, famille) in [
      ('COMPRIME PELLICULE', FamilleForme.comprime),
      ('COMP. PELLI. SEC.', FamilleForme.comprime),
      ('COMRPIME', FamilleForme.comprime), // faute de la nomenclature
      ('DRG.', FamilleForme.comprime),
      ('GLES.', FamilleForme.gelule),
      ('GELLULE GASTRO RESISTANTE', FamilleForme.gelule),
      ('CAPSULE MOLLE', FamilleForme.gelule),
      ('SIROP', FamilleForme.buvable),
      ('SUSP.BUV.', FamilleForme.buvable),
      ('SOL. BUV. GTTES.', FamilleForme.buvable),
      ('POUDRE POUR SOLUTION BUVABLE EN SACHET DOSE', FamilleForme.sachet),
      ('GRANULE POUR SOLUTION BUVABLE EN SACHETS-DOSE', FamilleForme.sachet),
      ('SUPPO.', FamilleForme.suppositoire),
      ('SOL.INJ.', FamilleForme.injectable),
      ('PDRE.SOL.INJ.', FamilleForme.injectable),
      ('SOLUTION INJECTABLE ET BUVABLE', FamilleForme.injectable),
      ('SOLUTION A DILUER POUR PERFUSION', FamilleForme.injectable),
      ('COLLYRE EN SOLUTION', FamilleForme.collyre),
      ('PDE.OPHT.', FamilleForme.collyre),
      ('CREME DERM.', FamilleForme.cutane),
      ('GEL DERMIQUE', FamilleForme.cutane),
      ('POMMADE', FamilleForme.cutane),
      ('SUSPENSION POUR PULVERISATION NASALE', FamilleForme.nasal),
      ('PDRE. INHAL. EN GLES. + INHALATEUR', FamilleForme.inhalation),
      ('OVULE', FamilleForme.ovule),
      ('GAZ POUR INHALATION', FamilleForme.inhalation),
      ('SOLUTION CONCENTREE POUR HEMODIALYSE', FamilleForme.autre),
    ]) {
      test(libelle, () => expect(familleDeForme(libelle), famille));
    }
  });

  group('formes écrites sur l\'ordonnance', () {
    test('abréviations du médecin', () {
      expect(formesDansTexte('DOLIPRANE 1000 mg cp'), {FamilleForme.comprime});
      expect(formesDansTexte('Amoxil 500 gél. 1 gélule 3 fois/j'), {FamilleForme.gelule});
      expect(formesDansTexte('Augmentin 100mg/12,5mg sachet'), {FamilleForme.sachet});
      expect(formesDansTexte('Doliprane 300 mg suppo'), {FamilleForme.suppositoire});
      expect(formesDansTexte('Clamoxyl 250 sirop 1 c. mes. 3x/j'), {FamilleForme.buvable});
      expect(formesDansTexte('2 bouffées matin et soir'), {FamilleForme.inhalation});
      expect(formesDansTexte('Tobrex collyre 1 goutte'), {FamilleForme.collyre});
    });

    test('« gel » seul est ambigu (gélule ou gel cutané) : aucune forme', () {
      expect(formesDansTexte('Voltarene gel'), isEmpty);
    });

    test('« gél » avec accent : gélule', () {
      expect(formesDansTexte('Oméprazole 20 mg gél'), {FamilleForme.gelule});
      expect(formesDansTexte('Oméprazole 20 mg gél.'), {FamilleForme.gelule});
    });

    test('rien d\'écrit : aucune forme', () => expect(formesDansTexte('Doliprane 1000'), isEmpty));
  });

  group('forme écrite compatible avec la forme de la nomenclature', () {
    test('« sachet » écrit : sachet, ou poudre / granulés buvables (souvent en sachets)', () {
      expect(formeCompatible({FamilleForme.sachet}, 'POUDRE POUR SOLUTION BUVABLE'), isTrue);
      expect(formeCompatible({FamilleForme.sachet}, 'GRANULE POUR SOLUTION BUVABLE EN SACHETS-DOSE'), isTrue);
      expect(formeCompatible({FamilleForme.sachet}, 'SIROP'), isFalse);
      expect(formeCompatible({FamilleForme.sachet}, 'COMPRIME'), isFalse);
    });

    test('autres formes : même famille', () {
      expect(formeCompatible({FamilleForme.comprime}, 'COMP. PELLI. SEC.'), isTrue);
      expect(formeCompatible({FamilleForme.comprime}, 'GELULE'), isFalse);
    });
  });

  group('quantités', () {
    List<(double, String)> q(String s) => [for (final x in quantites(s)) (x.valeur, x.unite)];

    test('dosages de la nomenclature', () {
      expect(q('1000MG'), [(1000.0, 'MG')]);
      expect(q('1G'), [(1000.0, 'MG')]);
      expect(q('1G/125MG'), [(1000.0, 'MG'), (125.0, 'MG')]);
      expect(q('2,5MG'), [(2.5, 'MG')]);
      expect(q('250MG/5ML'), [(250.0, 'MG'), (5.0, 'ML')]);
      expect(q('50ΜG/DOSE'), [(0.05, 'MG')]); // mu grec majuscule
      expect(q('100UI/ML'), [(100.0, 'UI')]);
      expect(q('1G/FL. DE PDRE.'), [(1000.0, 'MG')]);
    });

    test('écritures du médecin', () {
      expect(q('Doliprane 1g cp'), [(1000.0, 'MG')]);
      expect(q('Augmentin 1 g / 125 mg'), [(1000.0, 'MG'), (125.0, 'MG')]);
      expect(q('Amoxil 500 gél.'), isEmpty); // « G » suivi de lettres : pas une unité
      expect(q('Kardégic 75 mg'), [(75.0, 'MG')]);
      expect(q('Vit D 200 000 UI'), [(200000.0, 'UI')]);
      expect(q('Eau 1,5 gr'), [(1500.0, 'MG')]);
    });

    test('même dosage', () {
      expect(memeDosage(quantites('1G/125MG'), quantites('1000 mg / 125 mg')), isTrue);
      expect(memeDosage(quantites('1G'), quantites('500mg')), isFalse);
    });
  });

  test('clé de nom : majuscules, sans accents ni ponctuation', () {
    expect(cleNom('Kardégic'), 'KARDEGIC');
    expect(cleNom('Amoxicilline / Acide clavulanique'), 'AMOXICILLINE ACIDE CLAVULANIQUE');
    expect(cleNom("L'ARGININE"), 'L ARGININE');
  });
}
