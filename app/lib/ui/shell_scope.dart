import 'package:flutter/widgets.dart';

/// Accès à la coque depuis un écran d'onglet (ex. « Voir l'analyse » depuis la fiche ouverte en Recherche).
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.showAnalysis, required super.child});

  /// Ouvre l'onglet Analyse à sa racine (l'ordonnance).
  final VoidCallback showAnalysis;

  static ShellScope? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope old) => false;
}
