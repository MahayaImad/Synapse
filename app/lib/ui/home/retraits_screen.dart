import 'package:flutter/material.dart';

import '../../data/product.dart';
import '../../data/retraits.dart';
import '../../data/store.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../product/product_screen.dart';
import '../widgets/product_tile.dart';

/// Produits retirés ou non renouvelés ; la fiche montre leurs équivalents en vigueur.
class RetraitsScreen extends StatefulWidget {
  const RetraitsScreen({super.key});

  @override
  State<RetraitsScreen> createState() => _RetraitsScreenState();
}

class _RetraitsScreenState extends State<RetraitsScreen> {
  ProductStatus _statut = ProductStatus.retire;
  NomenclatureStore? _store;
  List<Product> _produits = const [];
  Map<ProductStatus, int> _comptes = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = Services.of(context).store;
    if (!identical(store, _store)) {
      _store?.removeListener(_charger);
      _store = store..addListener(_charger);
      _charger();
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_charger);
    super.dispose();
  }

  void _charger() {
    final db = _store!.db;
    setState(() {
      _comptes = compteRetraits(db);
      _produits = retraits(db, _statut);
    });
  }

  void _choisir(ProductStatus s) {
    _statut = s;
    _charger();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    String n(ProductStatus s) => milliers(_comptes[s] ?? 0);
    return Scaffold(
      appBar: AppBar(title: Text(l.tuileRetraits, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 4),
          child: SegmentedButton<ProductStatus>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: ProductStatus.retire, label: Text(l.segmentRetires(n(ProductStatus.retire)))),
              ButtonSegment(
                  value: ProductStatus.nonRenouvele, label: Text(l.segmentNonRenouveles(n(ProductStatus.nonRenouvele)))),
            ],
            selected: {_statut},
            onSelectionChanged: (s) => _choisir(s.single),
          ),
        ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 28, 4),
          child: Text(l.retraitsAide, style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ),
        Expanded(
          child: Card(
            clipBehavior: Clip.antiAlias,
            margin: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 12),
            child: ListView.separated(
              key: PageStorageKey(_statut),
              itemCount: _produits.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
              itemBuilder: (context, i) {
                final p = _produits[i];
                return ProductTile(p, onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => ProductScreen(productId: p.id))));
              },
            ),
          ),
        ),
      ]),
    );
  }
}
