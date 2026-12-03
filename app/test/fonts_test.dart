import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Nunito embarquée en instances statiques : chaque graisse utilisée par le thème doit être déclarée et présente.
void main() {
  const graisses = {
    400: 'Nunito-Regular.ttf',
    500: 'Nunito-Medium.ttf',
    600: 'Nunito-SemiBold.ttf',
    700: 'Nunito-Bold.ttf',
    800: 'Nunito-ExtraBold.ttf', // titres et pastilles des maquettes
  };

  final pubspec = File('pubspec.yaml').readAsStringSync();

  for (final MapEntry(key: poids, value: fichier) in graisses.entries) {
    test('Nunito $poids déclarée et présente', () {
      expect(File('assets/fonts/$fichier').existsSync(), isTrue, reason: fichier);
      final declaration = RegExp('- asset: assets/fonts/${RegExp.escape(fichier)}\\n(\\s+weight: (\\d+))?');
      final m = declaration.firstMatch(pubspec);
      expect(m, isNotNull, reason: '$fichier absent de pubspec.yaml');
      expect(int.parse(m!.group(2) ?? '400'), poids);
    });
  }

  test('les captures chargent toutes les graisses Nunito', () {
    final config = File('test/flutter_test_config.dart').readAsStringSync();
    for (final f in graisses.values) {
      expect(config, contains("'$f'"));
    }
  });
}
