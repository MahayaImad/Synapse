import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'analyse.dart';
import 'api_settings.dart';
import 'fiche_vidal.dart';
import 'axone.dart';
import 'conseils.dart';
import 'effets.dart';

enum ApiFailure { notConfigured, unreachable, timeout, unauthorized, server, invalidResponse }

/// Échec d'appel à l'API ; le message ne contient jamais la clé d'accès.
class ApiException implements Exception {
  const ApiException(this.failure, [this.detail = '']);

  final ApiFailure failure;
  final String detail;

  @override
  String toString() => 'ApiException(${failure.name}${detail.isEmpty ? '' : ': $detail'})';
}

/// Versions des données du serveur (GET /v1/version).
class ServerVersion {
  const ServerVersion({required this.nomenclature, required this.vidalDate, required this.vidalLivraison});

  final String nomenclature;
  final String vidalDate;
  final String vidalLivraison;

  static ServerVersion fromJson(Object? j) {
    if (j case {'nomenclature': final String n, 'vidal': {'date': final String d, 'livraison': final String l}}) {
      return ServerVersion(nomenclature: n, vidalDate: d, vidalLivraison: l);
    }
    throw const ApiException(ApiFailure.invalidResponse, 'version');
  }
}

/// Client de l'API Synapse (serveur en Algérie). N'envoie que des identifiants de produits.
class ApiClient {
  ApiClient({required this.client, required this.settings, this.timeout = const Duration(seconds: 10)});

  final http.Client client;
  final ApiSettings settings;
  final Duration timeout;

  Future<void> health() async {
    await _send('GET', '/v1/sante', withKey: false);
  }

  Future<ServerVersion> version() async => ServerVersion.fromJson(await _send('GET', '/v1/version'));

  /// Santé (sans clé) puis version (avec clé) : distingue « serveur injoignable » de « clé refusée ».
  Future<ServerVersion> testConnection() async {
    await health();
    return version();
  }

  /// Interactions entre 2 et 30 produits (doublons retirés). Seuls les identifiants partent.
  Future<ResultatAnalyse> analyser(List<String> ids) async {
    final produits = ids.toSet().toList();
    if (produits.length < 2 || produits.length > 30) {
      throw ArgumentError.value(produits.length, 'ids', 'de 2 à 30 produits distincts');
    }
    return ResultatAnalyse.fromJson(await _send('POST', '/v1/analyse', body: {'produits': produits}));
  }

  /// Effets indésirables VIDAL de 1 à 30 produits (doublons retirés), par appareil. Seuls les identifiants partent.
  Future<ResultatEffets> effets(List<String> ids) async {
    final produits = ids.toSet().toList();
    if (produits.isEmpty || produits.length > 30) {
      throw ArgumentError.value(produits.length, 'ids', 'de 1 à 30 produits distincts');
    }
    return ResultatEffets.fromJson(await _send('POST', '/v1/effets', body: {'produits': produits}));
  }

  /// Conseils au patient (VIDAL) de 1 à 30 produits (doublons retirés). Seuls les identifiants partent.
  Future<ResultatConseils> conseils(List<String> ids) async {
    final produits = ids.toSet().toList();
    if (produits.isEmpty || produits.length > 30) {
      throw ArgumentError.value(produits.length, 'ids', 'de 1 à 30 produits distincts');
    }
    return ResultatConseils.fromJson(await _send('POST', '/v1/conseils', body: {'produits': produits}));
  }

  /// Un tour de conversation avec Axone : ordonnance en cours (0 à 30 identifiants) et conversation (20 tours au
  /// plus, sans donnée patient). Rien d'autre ne part ; la rédaction par Claude peut prendre plusieurs secondes.
  Future<ReponseAxone> axone(List<String> ids, List<Map<String, String>> messages) async {
    final produits = ids.toSet().toList();
    if (produits.length > 30) throw ArgumentError.value(produits.length, 'ids', '30 produits au plus');
    if (messages.isEmpty || messages.length > 20 || messages.last['role'] != 'pharmacien') {
      throw ArgumentError.value(messages.length, 'messages', '1 à 20 tours, le dernier du pharmacien');
    }
    return ReponseAxone.fromJson(await _send('POST', '/v1/axone',
        body: {'produits': produits, 'messages': messages}, timeout: timeout * 5));
  }

  /// Fiche VIDAL complète d'un groupe DCI (référence d'une réponse). Rien d'autre que le numéro ne part.
  Future<FicheVidal> fiche(int groupe) async => FicheVidal.fromJson(await _send('GET', '/v1/fiches/$groupe'));

  Future<Object?> _send(String method, String path, {Object? body, bool withKey = true, Duration? timeout}) async {
    final delai = timeout ?? this.timeout;
    final key = withKey ? await settings.key() : null;
    if (settings.address.isEmpty || (withKey && (key == null || key.isEmpty))) {
      throw const ApiException(ApiFailure.notConfigured);
    }
    final request = http.Request(method, Uri.parse('${settings.address}$path'));
    request.headers['Accept'] = 'application/json';
    if (key != null) request.headers['X-Cle-API'] = key;
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await client.send(request).timeout(delai)).timeout(delai);
    } on TimeoutException {
      throw const ApiException(ApiFailure.timeout);
    } on SocketException catch (e) {
      throw ApiException(ApiFailure.unreachable, e.message);
    } on http.ClientException catch (e) {
      throw ApiException(ApiFailure.unreachable, e.message);
    } on HandshakeException {
      throw const ApiException(ApiFailure.unreachable, 'TLS');
    }
    if (response.statusCode == 401 || response.statusCode == 403) throw const ApiException(ApiFailure.unauthorized);
    if (response.statusCode != 200) throw ApiException(ApiFailure.server, 'HTTP ${response.statusCode}');
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const ApiException(ApiFailure.invalidResponse, 'JSON');
    }
  }
}
