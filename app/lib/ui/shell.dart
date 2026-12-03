import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'about/about_screen.dart';
import 'analysis/analysis_screen.dart';
import 'axone/axone_screen.dart';
import 'home/home_screen.dart';
import 'search/search_screen.dart';
import 'shell_scope.dart';

/// Onglets de la barre du bas, dans l'ordre affiché.
enum ShellTab { home, search, analysis, axone, about }

/// Coque de l'app : barre de navigation du bas (Accueil, Recherche, Analyse, Axone, À propos).
///
/// Chaque onglet a son propre [Navigator] : la fiche s'ouvre dans l'onglet et la barre reste visible ;
/// changer d'onglet conserve l'état (saisie et résultats de la recherche). Un onglet n'est construit
/// qu'à sa première visite.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = ShellTab.home});

  final ShellTab initialTab;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late ShellTab _tab = widget.initialTab;
  final _navigators = {for (final t in ShellTab.values) t: GlobalKey<NavigatorState>()};
  final _visited = <ShellTab>{};

  void _select(int index) {
    final t = ShellTab.values[index];
    if (t == _tab) {
      _navigators[t]!.currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _tab = t);
    }
  }

  final _searchRequests = _Signal();

  @override
  void dispose() {
    _searchRequests.dispose();
    super.dispose();
  }

  /// Ouvre [t] à sa racine.
  void _show(ShellTab t) {
    _navigators[t]!.currentState?.popUntil((r) => r.isFirst);
    setState(() => _tab = t);
  }

  void _showSearch() {
    _show(ShellTab.search);
    _searchRequests.ping();
  }

  Widget _root(ShellTab t, AppLocalizations l) => switch (t) {
        ShellTab.home => const HomeScreen(),
        ShellTab.search => const SearchScreen(),
        ShellTab.analysis => const AnalysisScreen(),
        ShellTab.axone => const AxoneScreen(),
        ShellTab.about => const AboutScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    _visited.add(_tab);
    return ShellScope(
      showAnalysis: () => _show(ShellTab.analysis),
      showSearch: _showSearch,
      showAbout: () => _show(ShellTab.about),
      showAxone: () => _show(ShellTab.axone),
      searchRequests: _searchRequests,
      child: Scaffold(
      body: IndexedStack(
        index: _tab.index,
        children: [
          for (final t in ShellTab.values)
            if (_visited.contains(t))
              NavigatorPopHandler<Object?>(
                enabled: t == _tab,
                onPopWithResult: (_) => _navigators[t]!.currentState?.maybePop(),
                child: Navigator(
                  key: _navigators[t],
                  onGenerateRoute: (settings) =>
                      MaterialPageRoute<void>(settings: settings, builder: (c) => _root(t, AppLocalizations.of(c))),
                ),
              )
            else
              const SizedBox.shrink(),
        ],
      ),
      // Cinq onglets : texte de la barre agrandi au plus ×1,1 pour que les libellés tiennent sur une ligne
      // (le contenu des écrans suit, lui, la taille choisie par l'utilisateur).
      bottomNavigationBar: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.1,
        child: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: _select,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l.navHome),
          NavigationDestination(icon: const Icon(Icons.search), label: l.navSearch),
          NavigationDestination(
              icon: const Icon(Icons.description_outlined), selectedIcon: const Icon(Icons.description), label: l.navAnalysis),
          NavigationDestination(
              icon: const Icon(Icons.forum_outlined), selectedIcon: const Icon(Icons.forum), label: l.navAxone),
          NavigationDestination(icon: const Icon(Icons.info_outline), selectedIcon: const Icon(Icons.info), label: l.navAbout),
        ],
      ),
      ),
    ),
    );
  }
}

class _Signal extends ChangeNotifier {
  void ping() => notifyListeners();
}
