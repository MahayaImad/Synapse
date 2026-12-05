import 'package:flutter/widgets.dart';

import 'data/api_client.dart';
import 'data/api_settings.dart';
import 'data/axone.dart';
import 'data/ordonnance.dart';
import 'data/settings.dart';
import 'data/store.dart';
import 'data/update_service.dart';
import 'lecture/service_lecture.dart';

/// Dépendances de l'app, accessibles depuis tous les écrans.
class Services extends InheritedWidget {
  const Services({super.key, required this.store, required this.updates, required this.settings, required this.api,
      required this.apiClient, required this.ordonnance, required this.axone, required this.lecture, required super.child});

  final NomenclatureStore store;
  final UpdateService updates;
  final Settings settings;

  /// Serveur d'analyse (adresse, clé) et client de l'API.
  final ApiSettings api;
  final ApiClient apiClient;

  /// Ordonnance en cours, en mémoire seulement.
  final Ordonnance ordonnance;

  /// Conversation avec Axone, en mémoire seulement.
  final ConversationAxone axone;

  /// Lecture des ordonnances imprimées sur le téléphone.
  final ServiceLecture lecture;

  static Services of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>() ?? (throw StateError('Services absent'));

  @override
  bool updateShouldNotify(Services old) =>
      old.store != store || old.updates != updates || old.settings != settings || old.api != api || old.apiClient != apiClient ||
      old.ordonnance != ordonnance || old.axone != axone || old.lecture != lecture;
}
