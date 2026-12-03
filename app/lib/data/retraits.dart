import 'nomenclature_db.dart';
import 'product.dart';

/// Produits retirés ou non renouvelés : les retraits les plus récents d'abord (sans date à la fin), puis par marque.
List<Product> retraits(NomenclatureDb db, ProductStatus statut) {
  if (statut == ProductStatus.enVigueur) throw ArgumentError.value(statut, 'statut');
  final rows = db.raw.select(
    'SELECT * FROM produit WHERE statut = ? '
    'ORDER BY date_retrait IS NULL, date_retrait DESC, marque, dosage, rowid',
    [statut.dbValue],
  );
  return [for (final r in rows) Product.fromRow(r)];
}

/// Nombre de produits retirés et non renouvelés.
Map<ProductStatus, int> compteRetraits(NomenclatureDb db) {
  final n = {ProductStatus.retire: 0, ProductStatus.nonRenouvele: 0};
  for (final r in db.raw.select('SELECT statut, COUNT(*) AS n FROM produit GROUP BY statut')) {
    final s = ProductStatus.values.where((s) => s.dbValue == r['statut']).firstOrNull;
    if (s != null && s != ProductStatus.enVigueur) n[s] = r['n'] as int;
  }
  return n;
}
