import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Coffre pour les secrets (clé d'accès de l'API) : Keystore Android en production, mémoire en test.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class KeystoreSecretStore implements SecretStore {
  const KeystoreSecretStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _storage.delete(key: key) : _storage.write(key: key, value: value);
}

class MemorySecretStore implements SecretStore {
  final _values = <String, String>{};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? _values.remove(key) : _values[key] = value;
}

enum AddressError { invalid, httpPublic }

/// Adresse et clé du serveur d'analyse. L'adresse va dans les préférences, la clé dans le coffre seulement.
class ApiSettings extends ChangeNotifier {
  ApiSettings._(this._prefs, this._secrets, this._hasKey);

  /// Valeur par défaut fixée au build : --dart-define=SYNAPSE_API_URL=http://192.168.100.33:8100
  static final buildAddress = () {
    final a = normalize(const String.fromEnvironment('SYNAPSE_API_URL'));
    return addressError(a) == null ? a : '';
  }();

  static const _addressKey = 'api_address';
  static const _secretKey = 'api_key';

  static Future<ApiSettings> load(SecretStore secrets) async {
    final prefs = await SharedPreferences.getInstance();
    final key = await secrets.read(_secretKey);
    return ApiSettings._(prefs, secrets, key != null && key.isNotEmpty);
  }

  final SharedPreferences _prefs;
  final SecretStore _secrets;
  bool _hasKey;

  String get address => _prefs.getString(_addressKey) ?? buildAddress;
  bool get hasKey => _hasKey;
  bool get configured => address.isNotEmpty && _hasKey;

  /// Lue à chaque requête ; jamais affichée ni journalisée.
  Future<String?> key() => _secrets.read(_secretKey);

  static String normalize(String address) {
    var a = address.trim();
    while (a.endsWith('/')) {
      a = a.substring(0, a.length - 1);
    }
    return a;
  }

  /// Préfixe facultatif (API servie sous un chemin, ex. https://mahaya.ddns.me/synapse) : segments simples.
  static final _prefixe = RegExp(r'^(/[A-Za-z0-9._~-]+)*/?$');

  /// https pour tout hôte ; http seulement vers une adresse IPv4 privée (serveur sur le réseau local).
  /// Un préfixe de chemin est accepté ; jamais d'identifiants, de requête ni de fragment dans l'adresse.
  static AddressError? addressError(String address) {
    final a = normalize(address);
    final uri = Uri.tryParse(a);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment ||
        a.contains(' ') || !_prefixe.hasMatch(uri.path)) {
      return AddressError.invalid;
    }
    return switch (uri.scheme) {
      'https' => null,
      'http' => _isPrivateIpv4(uri.host) ? null : AddressError.httpPublic,
      _ => AddressError.invalid,
    };
  }

  static bool _isPrivateIpv4(String host) {
    final parts = host.split('.');
    if (parts.length != 4) return false;
    final n = parts.map(int.tryParse).toList();
    if (n.any((x) => x == null || x < 0 || x > 255)) return false;
    final (a, b) = (n[0]!, n[1]!);
    return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
  }

  /// Vide = serveur non configuré.
  Future<void> setAddress(String address) async {
    final a = normalize(address);
    if (a.isNotEmpty && addressError(a) != null) throw ArgumentError.value(address, 'address', 'adresse refusée');
    await _prefs.setString(_addressKey, a);
    notifyListeners();
  }

  /// Vide = clé supprimée.
  Future<void> setKey(String key) async {
    final k = key.trim();
    await _secrets.write(_secretKey, k.isEmpty ? null : k);
    _hasKey = k.isNotEmpty;
    notifyListeners();
  }
}
