import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/product.dart';
import '../../data/search.dart';
import '../../data/store.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../theme.dart';
import '../product/product_screen.dart';
import '../widgets/product_tile.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<Product> _results = const [];
  String _query = '';
  NomenclatureStore? _store;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = Services.of(context).store;
    if (!identical(store, _store)) {
      _store?.removeListener(_rerun);
      _store = store..addListener(_rerun);
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_rerun);
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _rerun() => _run(_query);

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), () => _run(q));
  }

  void _run(String q) {
    _debounce?.cancel();
    if (!mounted) return;
    setState(() {
      _query = q;
      _results = q.trim().isEmpty ? const [] : search(_store!.db, q);
    });
  }

  void _open(Product p) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductScreen(productId: p.id)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final version = versionLabel(Services.of(context).store.meta.version);
    final chrome = theme.extension<ChromeColors>()!;
    return Scaffold(
      body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Bandeau bleu acier qui porte le champ (maquette 3) ; il passe sous la barre d'état.
            Material(
              key: const Key('search-header'),
              color: chrome.header,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 14),
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: _onChanged,
                    onSubmitted: _run,
                    style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurface),
                    decoration: InputDecoration(
                      hintText: l.searchHint,
                      prefixIcon: const Icon(Icons.search),
                      // Sur le bandeau, le champ blanc se détache seul : pas de contour au repos.
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: theme.colorScheme.surfaceContainerLowest)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: chrome.navIndicator, width: 2)),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                              icon: const Icon(Icons.close),
                              onPressed: () {
                                _debounce?.cancel();
                                _controller.clear();
                                _run('');
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 28, 4),
              child: Text(l.nomenclatureVersion(version),
                  style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
            Expanded(child: _body(l, theme, version)),
          ],
      ),
    );
  }

  Widget _body(AppLocalizations l, ThemeData theme, String version) {
    if (_query.trim().isEmpty) {
      return _Message(icon: Icons.manage_search, title: l.searchEmptyHelp);
    }
    if (_results.isEmpty) {
      return _Message(icon: Icons.search_off, title: l.noResults(_query.trim()), body: l.noResultsHelp);
    }
    // Résultats regroupés dans une carte blanche sur le fond gris.
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsetsDirectional.only(top: 4, bottom: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < _results.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            ProductTile(_results[i], onTap: () => _open(_results[i])),
          ],
        ]),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, this.body});

  final IconData icon;
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(32, 48, 32, 32),
      child: Column(children: [
        Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        if (body != null) ...[
          const SizedBox(height: 8),
          Text(body!, textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ]),
    );
  }
}
