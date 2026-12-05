import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/product.dart';
import '../../data/search.dart';
import '../../data/store.dart';
import '../../l10n/app_localizations.dart';
import '../../services.dart';
import '../format.dart';
import '../analysis/ajout.dart';
import '../theme.dart';
import '../product/product_screen.dart';
import '../shell_scope.dart';
import '../widgets/product_tile.dart';

/// Recherche dans la nomenclature. En mode ajout (depuis l'analyse, écran 3) : bouton « + » sur chaque
/// résultat, « Ajouté » pour ceux déjà dans l'ordonnance, « Fermer » et « Terminé ».
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.addMode = false});

  final bool addMode;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Listenable? _requests;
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
    // Recherche demandée depuis l'Accueil : la saisie reprend le focus (onglet déjà construit).
    final requests = widget.addMode ? null : ShellScope.maybeOf(context)?.searchRequests;
    if (!identical(requests, _requests)) {
      _requests?.removeListener(_focusRequested);
      _requests = requests?..addListener(_focusRequested);
    }
  }

  void _focusRequested() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });

  @override
  void dispose() {
    _store?.removeListener(_rerun);
    _requests?.removeListener(_focusRequested);
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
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

  /// Champ vidé et focus rendu : prêt pour le médicament suivant.
  void _effacer() {
    if (!mounted) return;
    _debounce?.cancel();
    _controller.clear();
    _run('');
    _focus.requestFocus();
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
                  padding: EdgeInsetsDirectional.fromSTEB(widget.addMode ? 4 : 16, 10, 16, 14),
                  child: Row(children: [
                    if (widget.addMode)
                      IconButton(
                        tooltip: l.close,
                        color: chrome.onHeader,
                        onPressed: () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close),
                      ),
                    Expanded(
                  child: TextField(
                    controller: _controller,
                    focusNode: _focus,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    onChanged: _onChanged,
                    onSubmitted: _run,
                    style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurface),
                    decoration: InputDecoration(
                      hintText: l.searchHint,
                      prefixIcon: const Icon(Icons.search),
                      // Contour et focus propres au bandeau (le primaire clair s'y confondrait).
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: chrome.headerFieldBorder)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(26), borderSide: BorderSide(color: chrome.headerFocus, width: 2)),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                              icon: const Icon(Icons.close),
                              onPressed: _effacer,
                            ),
                    ),
                  ),
                    ),
                  ]),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 28, 4),
              child: Text(l.nomenclatureVersion(version),
                  style: theme.textTheme.labelMedium!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
            Expanded(
              child: widget.addMode
                  ? ListenableBuilder(
                      listenable: Services.of(context).ordonnance, builder: (_, _) => _body(l, theme, version))
                  : _body(l, theme, version),
            ),
            if (widget.addMode) _Termine(),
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
            ProductTile(_results[i],
                onTap: () => _open(_results[i]), action: widget.addMode ? BoutonAjoutLigne(_results[i], onAjoute: _effacer) : null),
          ],
        ]),
      ),
    );
  }
}

/// Pied du mode ajout : « Terminé · N médicaments ».
class _Termine extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = Theme.of(context).colorScheme;
    final o = Services.of(context).ordonnance;
    return DecoratedBox(
      decoration: BoxDecoration(color: s.surfaceContainerLowest, border: Border(top: BorderSide(color: s.outlineVariant))),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
          child: ListenableBuilder(
            listenable: o,
            builder: (context, _) => FilledButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: Text(o.produits.isEmpty ? l.done : l.doneCount(o.produits.length)),
            ),
          ),
        ),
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
