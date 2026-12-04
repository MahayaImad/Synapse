import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/app.dart';
import 'package:synapse/data/api_client.dart';
import 'package:synapse/data/api_settings.dart';
import 'package:synapse/data/axone.dart';
import 'package:synapse/data/ordonnance.dart';
import 'package:synapse/data/settings.dart';
import 'package:synapse/data/store.dart';
import 'package:synapse/data/update_service.dart';

import 'data/store_test.dart' show assetsFrom;

/// Dépendances réelles sur le fichier de test, réseau simulé.
class Harness {
  Harness._(this.dir, this.store, this.settings, this.updates, this.api, this.apiClient)
      : ordonnance = Ordonnance(apiClient.analyser, effets: apiClient.effets),
        axone = ConversationAxone(apiClient.axone);

  final Directory dir;
  final NomenclatureStore store;
  final Settings settings;
  final UpdateService updates;
  final ApiSettings api;
  final ApiClient apiClient;
  final Ordonnance ordonnance;
  final ConversationAxone axone;

  /// [apiHandler] simule le serveur d'analyse ; [apiAddress] et [apiKey] le préconfigurent.
  static Future<Harness> create({http.Client? client, String manifestUrl = '', MockClientHandler? apiHandler,
      String apiAddress = '', String apiKey = ''}) async {
    final dir = Directory.systemTemp.createTempSync();
    final store = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File('test/fixtures/nomenclature-test.sqlite'), '2026-08'));
    await store.init();
    SharedPreferences.setMockInitialValues(manifestUrl.isEmpty ? {} : {'manifest_url': manifestUrl});
    final settings = await Settings.load();
    final updates = UpdateService(
      client: client ?? MockClient((_) async => http.Response('', 404)),
      store: store,
      manifestUrl: () async => settings.manifestUrl,
      onUnmeteredNetwork: () async => true,
    );
    final api = await ApiSettings.load(MemorySecretStore());
    if (apiAddress.isNotEmpty) await api.setAddress(apiAddress);
    if (apiKey.isNotEmpty) await api.setKey(apiKey);
    final apiClient = ApiClient(client: MockClient(apiHandler ?? (_) async => http.Response('', 404)), settings: api);
    return Harness._(dir, store, settings, updates, api, apiClient);
  }

  Widget app(Widget home, {GlobalKey<ScaffoldMessengerState>? messenger}) =>
      SynapseApp(store: store, updates: updates, settings: settings, api: api, apiClient: apiClient, ordonnance: ordonnance, axone: axone, home: home,
          messengerKey: messenger);

  void dispose() {
    ordonnance.dispose();
    axone.dispose();
    store.dispose();
    dir.deleteSync(recursive: true);
  }
}
