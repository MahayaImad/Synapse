import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'about/about_screen.dart';
import 'analysis/analysis_screen.dart';
import 'search/search_screen.dart';
import 'shell_scope.dart';

/// Onglets de la barre du bas, dans l'ordre affiché.
enum ShellTab { home, search, analysis, about }

/// Coque de l'app : barre de navigation du bas (Accueil, Recherche, Analyse, À propos).
///
/// Chaque onglet a son propre [Navigator] : la fiche s'ouvre dans l'onglet et la barre reste visible ;
/// changer d'onglet conserve l'état (saisie et résultats de la recherche). Un onglet n'est construit
/// qu'à sa première visite.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = ShellTab.search});

  /// Recherche tant que l'accueil n'existe pas.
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

  void _showAnalysis() {
    _navigators[ShellTab.analysis]!.currentState?.popUntil((r) => r.isFirst);
    setState(() => _tab = ShellTab.analysis);
  }

  Widget _root(ShellTab t, AppLocalizations l) => switch (t) {
        ShellTab.home => ComingSoonScreen(title: l.navHome, message: l.homeSoon, icon: Icons.home_outlined),
        ShellTab.search => const SearchScreen(),
        ShellTab.analysis => const AnalysisScreen(),
        ShellTab.about => const AboutScreen(),
      };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    _visited.add(_tab);
    return ShellScope(
      showAnalysis: _showAnalysis,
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab.index,
        onDestinationSelected: _select,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l.navHome),
          NavigationDestination(icon: const Icon(Icons.search), label: l.navSearch),
          NavigationDestination(
              icon: const Icon(Icons.description_outlined), selectedIcon: const Icon(Icons.description), label: l.navAnalysis),
          NavigationDestination(icon: const Icon(Icons.info_outline), selectedIcon: const Icon(Icons.info), label: l.navAbout),
        ],
      ),
    ),
    );
  }
}

/// Écran temporaire d'un onglet pas encore livré.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.message, required this.icon});

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ExcludeSemantics(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: theme.colorScheme.secondaryContainer,
                child: Icon(icon, size: 40, color: theme.colorScheme.onSecondaryContainer),
              ),
            ),
            const SizedBox(height: 16),
            Text(l.comingSoon, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge!.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ]),
        ),
      ),
    );
  }
}
