/// Index de lecture construit depuis la nomenclature embarquée : noms (marques et DCI) et leurs produits.
library;

import '../data/nomenclature_db.dart';
import '../data/product.dart';
import 'appariement.dart';
import 'normalisation.dart';

/// Sels et mots de forme chimique que le médecin n'écrit pas (« amlodipine » pour « AMLODIPINE BESILATE »).
const sels = {
  'CHLORHYDRATE', 'DICHLORHYDRATE', 'BROMHYDRATE', 'BESILATE', 'MALEATE', 'FUMARATE', 'HEMIFUMARATE', 'SUCCINATE',
  'TARTRATE', 'CITRATE', 'ACETATE', 'MESILATE', 'MESYLATE', 'SULFATE', 'PHOSPHATE', 'NITRATE', 'LACTATE',
  'GLUCONATE', 'SODIQUE', 'POTASSIQUE', 'CALCIQUE', 'MAGNESIEN', 'MAGNESIUM', 'MONOHYDRATE', 'DIHYDRATE',
  'TRIHYDRATE', 'SESQUIHYDRATE', 'ANHYDRE', 'BASE', 'HYDROCHLORIDE', 'S', 'F', 'DE', 'D',
};

/// DCI telle que le médecin l'écrit : substances sans leur sel (« AMLODIPINE », « PARACETAMOL CODEINE »).
String dciSansSel(String dci) => [
      for (final substance in dci.split('/'))
        () {
          final mots = cleNom(substance).split(' ').where((m) => m.isNotEmpty).toList();
          final reste = [for (final m in mots) if (!sels.contains(m)) m];
          return (reste.isEmpty ? mots : reste).join(' ');
        }(),
    ].where((s) => s.isNotEmpty).join(' ');

/// Clé de dosage comparable : quantités actives normalisées (« 1G » = « 1000 MG »), sinon le texte.
String cleDosage(String dosage) {
  final q = [for (final x in quantites(dosage)) if (x.unite == 'MG' || x.unite == 'UI') x];
  return q.isEmpty ? cleNom(dosage) : q.join('+');
}

class IndexNomenclature {
  IndexNomenclature(Iterable<Product> produits) {
    final noms = <NomConnu>[];
    for (final p in produits) {
      final marque = cleNom(p.marque);
      if (marque.isNotEmpty) {
        (_parMarque[marque] ??= []).add(p);
        noms.add(NomConnu(p.marque, TypeNom.marque));
      }
      for (final variante in {cleNom(p.dci), dciSansSel(p.dci)}) {
        if (variante.isEmpty) continue;
        (_parDci[variante] ??= []).add(p);
        noms.add(NomConnu(variante, TypeNom.dci));
      }
    }
    this.noms = IndexNoms(noms);
  }

  factory IndexNomenclature.depuis(NomenclatureDb db) =>
      IndexNomenclature(db.raw.select('SELECT * FROM produit ORDER BY rowid').map(Product.fromRow));

  late final IndexNoms noms;
  final _parMarque = <String, List<Product>>{};
  final _parDci = <String, List<Product>>{};

  List<Product> produits(NomConnu nom) =>
      (nom.type == TypeNom.marque ? _parMarque[nom.cle] : _parDci[nom.cle]) ?? const [];
}
