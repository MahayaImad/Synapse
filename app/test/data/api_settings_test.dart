import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synapse/data/api_settings.dart';

void main() {
  group('adresse du serveur', () {
    test('https accepté pour tout hôte', () {
      expect(ApiSettings.addressError('https://api.synapse.dz'), isNull);
      expect(ApiSettings.addressError('https://api.synapse.dz:8443/'), isNull);
    });

    test('http accepté seulement pour une adresse IP privée (réseau local)', () {
      for (final ok in ['http://192.168.100.33:8100', 'http://10.0.0.5:8100', 'http://172.16.0.2', 'http://172.31.255.1:80']) {
        expect(ApiSettings.addressError(ok), isNull, reason: ok);
      }
      for (final ko in ['http://mahaya.ddns.me:8100', 'http://8.8.8.8', 'http://172.32.0.1', 'http://192.169.1.1']) {
        expect(ApiSettings.addressError(ko), AddressError.httpPublic, reason: ko);
      }
    });

    test('chemin accepté : API servie sous un préfixe (plusieurs applications sur le même domaine)', () {
      for (final ok in ['https://mahaya.ddns.me/synapse', 'https://mahaya.ddns.me/synapse/', 'https://h.dz/apps/synapse',
        'http://192.168.100.33/synapse']) {
        expect(ApiSettings.addressError(ok), isNull, reason: ok);
      }
      expect(ApiSettings.normalize('https://mahaya.ddns.me/synapse/'), 'https://mahaya.ddns.me/synapse');
    });

    test('adresse invalide', () {
      for (final ko in ['', '192.168.100.33:8100', 'ftp://192.168.1.1', 'https://', 'http://192.168.1.1/v1/analyse?x',
        'https://mahaya.ddns.me/synapse#x', 'https://u:p@mahaya.ddns.me/synapse', 'https://mahaya.ddns.me/a b']) {
        expect(ApiSettings.addressError(ko), isNotNull, reason: ko);
      }
    });

    test('normalisée : espaces et barre finale retirés', () {
      expect(ApiSettings.normalize(' http://192.168.100.33:8100/ '), 'http://192.168.100.33:8100');
    });
  });

  group('enregistrement', () {
    late MemorySecretStore secrets;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      secrets = MemorySecretStore();
    });

    test('adresse dans les préférences, clé dans le coffre seulement', () async {
      final s = await ApiSettings.load(secrets);
      expect(s.address, '');
      expect(s.hasKey, isFalse);
      await s.setAddress('http://192.168.100.33:8100/');
      await s.setKey('  secret-123  ');
      final again = await ApiSettings.load(secrets);
      expect(again.address, 'http://192.168.100.33:8100');
      expect(again.hasKey, isTrue);
      expect(await again.key(), 'secret-123');
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('secret-123')), reason: 'la clé ne doit jamais aller dans les préférences');
      }
    });

    test('adresse refusée : rien n\'est enregistré', () async {
      final s = await ApiSettings.load(secrets);
      expect(() => s.setAddress('http://mahaya.ddns.me:8100'), throwsArgumentError);
      expect(s.address, '');
    });

    test('clé vide : supprimée', () async {
      final s = await ApiSettings.load(secrets);
      await s.setKey('abc');
      await s.setKey('');
      expect(s.hasKey, isFalse);
      expect(await s.key(), isNull);
    });

    test('notifie les écrans à chaque changement', () async {
      final s = await ApiSettings.load(secrets);
      var n = 0;
      s.addListener(() => n++);
      await s.setAddress('https://api.synapse.dz');
      await s.setKey('k');
      expect(n, 2);
    });

    test('configuré seulement avec adresse et clé', () async {
      final s = await ApiSettings.load(secrets);
      expect(s.configured, isFalse);
      await s.setAddress('https://api.synapse.dz');
      expect(s.configured, isFalse);
      await s.setKey('k');
      expect(s.configured, isTrue);
    });
  });
}
