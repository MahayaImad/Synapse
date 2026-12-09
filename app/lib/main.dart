import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'data/api_client.dart';
import 'data/api_settings.dart';
import 'data/axone.dart';
import 'data/ordonnance.dart';
import 'data/settings.dart';
import 'data/store.dart';
import 'data/update_service.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await start();
}

Future<void> start() async {
  runApp(const PreparingApp());
  final NomenclatureStore store;
  try {
    final dir = await getApplicationSupportDirectory();
    store = NomenclatureStore(dir: dir, loadAsset: rootBundle.load);
    await store.init();
  } catch (e) {
    runApp(StartupErrorApp(error: '$e', onRetry: () => unawaited(start())));
    return;
  }
  final settings = await Settings.load();
  final api = await ApiSettings.load(const KeystoreSecretStore());
  final apiClient = ApiClient(client: http.Client(), settings: api);
  final ordonnance = Ordonnance(apiClient.analyser, effets: apiClient.effets, conseils: apiClient.conseils);
  final axone = ConversationAxone(apiClient.axone);
  final updates = UpdateService(
    client: http.Client(),
    store: store,
    manifestUrl: () async => settings.manifestUrl,
    onUnmeteredNetwork: () async => (await Connectivity().checkConnectivity()).contains(ConnectivityResult.wifi),
  );
  final messenger = GlobalKey<ScaffoldMessengerState>();
  runApp(SynapseApp(store: store, updates: updates, settings: settings, api: api, apiClient: apiClient, ordonnance: ordonnance, axone: axone, messengerKey: messenger, home: const AppShell()));
  Future<void> tick() async {
    if (updates.due) notifyUpdate(messenger, await updates.check());
  }

  unawaited(tick());
  Timer.periodic(const Duration(hours: 1), (_) => tick());
}
