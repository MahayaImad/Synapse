import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/data/search.dart';
import 'package:synapse/data/store.dart';

import 'fixtures.dart';

/// Copie du fichier de test re-étiquetée à une autre version.
File relabel(Directory dir, String version, {String name = 'v.sqlite', String? dropBrand}) {
  final f = copyFixture(dir, name);
  final w = sqlite3.open(f.path);
  w.execute("UPDATE meta SET valeur = ? WHERE cle = 'version'", [version]);
  if (dropBrand != null) {
    w.execute('DELETE FROM produit WHERE marque = ?', [dropBrand]);
    w.execute("INSERT INTO produit_fts(produit_fts) VALUES('rebuild')");
    w.execute("INSERT INTO marque_trgm(marque_trgm) VALUES('rebuild')");
  }
  w.close();
  return f;
}

AssetBytes assetsFrom(File db, String version, {String? publication}) => (key) async {
      if (key.endsWith('manifest.json')) {
        return ByteData.sublistView(Uint8List.fromList(
            utf8.encode(jsonEncode({'version': version, 'published_at': ?publication}))));
      }
      return ByteData.sublistView(db.readAsBytesSync());
    };

void main() {
  late Directory root, dir;
  setUp(() {
    root = Directory.systemTemp.createTempSync();
    dir = Directory('${root.path}/app')..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('premier lancement : copie la base embarquée', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    expect(s.meta.version, '2026-08');
    expect(File('${dir.path}/nomenclature.sqlite').existsSync(), isTrue);
    s.dispose();
  });

  test('second lancement : pas de recopie', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    s.dispose();
    final installed = File('${dir.path}/nomenclature.sqlite');
    final before = installed.lastModifiedSync();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final s2 = NomenclatureStore(dir: dir, loadAsset: (k) async => throw StateError('asset relu : $k'));
    await expectLater(s2.init(), throwsStateError); // le manifeste embarqué est lu…
    final s3 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s3.init();
    expect(installed.lastModifiedSync(), before); // …mais la base n'est pas recopiée
    s3.dispose();
  });

  test('APK plus récent : recopie', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    s.dispose();
    final s2 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(relabel(root, '2026-10'), '2026-10'));
    await s2.init();
    expect(s2.meta.version, '2026-10');
    s2.dispose();
  });

  group('même version, autre publication (identifiants différents)', () {
    bool contient(NomenclatureStore s, String marque) =>
        s.db.raw.select('SELECT 1 FROM produit WHERE marque = ?', [marque]).isNotEmpty;

    test('nouvelle APK : sa publication remplace la copie installée', () async {
      final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08', publication: 'A'));
      await s.init();
      s.dispose();
      final autre = relabel(root, '2026-08', dropBrand: 'AMLOR');
      final s2 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(autre, '2026-08', publication: 'B'));
      await s2.init();
      expect(contient(s2, 'AMLOR'), isFalse, reason: 'publication B installée');
      s2.dispose();
    });

    test('copie installée par une ancienne app (sans repère) : remplacée', () async {
      final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
      await s.init();
      s.dispose();
      for (final f in dir.listSync().whereType<File>()) {
        if (!f.path.endsWith('nomenclature.sqlite')) f.deleteSync();
      }
      final autre = relabel(root, '2026-08', dropBrand: 'AMLOR');
      final s2 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(autre, '2026-08', publication: 'B'));
      await s2.init();
      expect(contient(s2, 'AMLOR'), isFalse);
      s2.dispose();
    });

    test('mise à jour reçue après l\'APK : conservée aux lancements suivants', () async {
      final assets = assetsFrom(File(fixtureDb), '2026-08', publication: 'A');
      final s = NomenclatureStore(dir: dir, loadAsset: assets);
      await s.init();
      final recue = relabel(dir, '2026-08', name: 'recue.sqlite', dropBrand: 'AMLOR');
      await s.install(recue);
      s.dispose();
      final s2 = NomenclatureStore(dir: dir, loadAsset: assets);
      await s2.init();
      expect(contient(s2, 'AMLOR'), isFalse, reason: 'la mise à jour reçue reste en place');
      s2.dispose();
    });

    test('version installée plus récente : jamais remplacée par l\'APK', () async {
      final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(relabel(root, '2026-10'), '2026-10', publication: 'X'));
      await s.init();
      s.dispose();
      final s2 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08', publication: 'B'));
      await s2.init();
      expect(s2.meta.version, '2026-10');
      s2.dispose();
    });
  });

  test('copie de l\'APK impossible : la base installée reste utilisée', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(relabel(root, '2026-07'), '2026-07'));
    await s.init();
    s.dispose();
    final failing = NomenclatureStore(dir: dir, loadAsset: (key) async {
      if (key.endsWith('manifest.json')) return assetsFrom(File(fixtureDb), '2026-08')(key);
      throw const FileSystemException('No space left on device');
    });
    await failing.init();
    expect(failing.meta.version, '2026-07');
    expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
    failing.dispose();
  });

  test('premier lancement sans espace : erreur explicite', () async {
    final failing = NomenclatureStore(dir: dir, loadAsset: (key) async {
      if (key.endsWith('manifest.json')) return assetsFrom(File(fixtureDb), '2026-08')(key);
      throw const FileSystemException('No space left on device');
    });
    await expectLater(failing.init(), throwsA(isA<FileSystemException>()));
    expect(failing.isReady, isFalse);
  });

  test('base installée de même version mais abîmée (quick_check) : recopie depuis l\'APK', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    s.dispose();
    final f = File('${dir.path}/nomenclature.sqlite');
    final bytes = f.readAsBytesSync();
    // Abîme une page de données au milieu du fichier (l'en-tête et le schéma restent lisibles).
    for (var i = bytes.length ~/ 2; i < bytes.length ~/ 2 + 4096; i++) {
      bytes[i] = 0xFF;
    }
    f.writeAsBytesSync(bytes);
    final s2 = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s2.init();
    expect(s2.db.raw.select('PRAGMA quick_check').first.values.first, 'ok');
    s2.dispose();
  });

  test('base installée corrompue : recopie depuis l\'APK', () async {
    File('${dir.path}/nomenclature.sqlite').writeAsStringSync('abîmé');
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    expect(s.meta.version, '2026-08');
    s.dispose();
  });

  test('install : remplace, notifie, et l\'ancienne lecture se termine', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    var notified = 0;
    s.addListener(() => notified++);
    final old = s.db;
    expect(search(old, 'doliprane'), isNotEmpty);
    await s.install(relabel(dir, '2026-09', name: 'telecharge.tmp', dropBrand: 'DOLIPRANE'));
    expect(s.meta.version, '2026-09');
    expect(notified, 1);
    expect(search(s.db, 'doliprane').map((p) => p.marque), isNot(contains('DOLIPRANE')));
    expect(File('${dir.path}/telecharge.tmp').existsSync(), isFalse);
    s.dispose();
  });

  test('install d\'un fichier invalide : ancienne base conservée', () async {
    final s = NomenclatureStore(dir: dir, loadAsset: assetsFrom(File(fixtureDb), '2026-08'));
    await s.init();
    final bad = File('${dir.path}/bad.tmp')..writeAsStringSync('rien');
    await expectLater(s.install(bad), throwsA(isA<NomenclatureFormatError>()));
    expect(s.meta.version, '2026-08');
    expect(search(s.db, 'doliprane'), isNotEmpty);
    s.dispose();
  });
}
