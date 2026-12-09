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
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/data/settings.dart';
import 'package:synapse/data/store.dart';
import 'package:synapse/data/update_service.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/lecture.dart';
import 'package:synapse/lecture/service_lecture.dart';

import 'data/store_test.dart' show assetsFrom;

/// Dépendances réelles sur le fichier de test, réseau simulé.
class Harness {
  Harness._(this.dir, this.store, this.settings, this.updates, this.api, this.apiClient)
      : ordonnance = Ordonnance(apiClient.analyser, effets: apiClient.effets, conseils: apiClient.conseils),
        axone = ConversationAxone(apiClient.axone);

  final Directory dir;
  final NomenclatureStore store;
  final Settings settings;
  final UpdateService updates;
  final ApiSettings api;
  final ApiClient apiClient;
  final Ordonnance ordonnance;
  final ConversationAxone axone;

  /// Lecture d'ordonnance simulée : aucune image choisie par défaut (pas d'appareil photo en test).
  ServiceLecture lecture = ServiceLecture(
    lecteur: FauxLecteur(const []),
    choisirImage: (_) async => null,
    indexer: (chemin) async => IndexNomenclature.depuis(NomenclatureDb.open(chemin)),
  );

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
          messengerKey: messenger, lecture: lecture);

  void dispose() {
    ordonnance.dispose();
    axone.dispose();
    store.dispose();
    dir.deleteSync(recursive: true);
  }
}

/// Faux lecteur de texte : renvoie des lignes fixées (ordonnance FICTIVE).
class FauxLecteur implements LecteurTexte {
  FauxLecteur(this.lignes);

  final List<LigneTexte> lignes;
  final lus = <String>[];

  @override
  Future<List<LigneTexte>> lire(String cheminImage) async {
    lus.add(cheminImage);
    return lignes;
  }
}
