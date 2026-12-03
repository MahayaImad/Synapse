import 'package:flutter/widgets.dart';

/// Accès à la coque depuis un écran d'onglet (ex. « Voir l'analyse » depuis la fiche ouverte en Recherche).
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.showAnalysis,
    required this.showSearch,
    required this.showAbout,
    required this.showAxone,
    required this.searchRequests,
    required super.child,
  });

  /// Ouvre l'onglet Analyse à sa racine (l'ordonnance).
  final VoidCallback showAnalysis;

  /// Ouvre l'onglet Recherche à sa racine, saisie prête.
  final VoidCallback showSearch;

  /// Ouvre l'onglet À propos.
  final VoidCallback showAbout;

  /// Ouvre l'onglet Axone (conversation en cours conservée).
  final VoidCallback showAxone;

  /// Notifié à chaque [showSearch] : l'écran de recherche reprend le focus.
  final Listenable searchRequests;

  static ShellScope? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => false;
}
