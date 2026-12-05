import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:synapse/data/nomenclature_db.dart';
import 'package:synapse/lecture/index_nomenclature.dart';
import 'package:synapse/lecture/lecture.dart';
import 'package:synapse/lecture/service_lecture.dart';
import 'package:synapse/ui/analysis/analysis_screen.dart';
import 'package:synapse/ui/lecture/lecture_screen.dart';

import '../app_harness.dart';
import 'screen.dart';

/// Ordonnance imprimée FICTIVE (test/fixtures/ordonnance-fictive.png) et les lignes que la lecture en rend.
final lignesFictives = [
  LigneTexte('Dr EXEMPLE Fictif — Médecine générale', const Rect.fromLTRB(40, 34, 519, 58)),
  LigneTexte('Patient : XXXXXXX   Âge : 34 ans', const Rect.fromLTRB(40, 80, 449, 109)),
  LigneTexte('ORDONNANCE', const Rect.fromLTRB(300, 156, 508, 175)),
  LigneTexte('1) DOLIPRANE 1G CP', const Rect.fromLTRB(40, 235, 343, 258)),
  LigneTexte('1 cp 3 fois par jour pendant 5 jours', const Rect.fromLTRB(70, 270, 493, 293)),
  LigneTexte('2) Amoxicilline 500 mg gélule', const Rect.fromLTRB(40, 334, 474, 360)),
  LigneTexte('1 gélule matin, midi et soir pendant 7 jours', const Rect.fromLTRB(70, 369, 590, 393)),
  LigneTexte('3) DOLIPRAN 500', const Rect.fromLTRB(40, 435, 293, 458)),
  LigneTexte('2 cp si douleur', const Rect.fromLTRB(70, 470, 248, 493)),
];

void main() {
  late Harness h;
  late Directory tmp;
  late List<String> images;
  tearDown(() {
    h.dispose();
    tmp.deleteSync(recursive: true);
  });

  Future<void> open(WidgetTester tester, List<LigneTexte> lignes,
      {Brightness brightness = Brightness.light, double textScale = 1, bool rtl = false}) async {
    tmp = Directory.systemTemp.createTempSync();
    images = [];
    h = (await tester.runAsync(Harness.create))!;
    h.lecture = ServiceLecture(
      lecteur: FauxLecteur(lignes),
      choisirImage: (_) async {
        final f = File('${tmp.path}/photo-${images.length}.png');
        File('test/fixtures/ordonnance-fictive.png').copySync(f.path);
        images.add(f.path);
        return f.path;
      },
      indexer: (chemin) async => IndexNomenclature.depuis(NomenclatureDb.open(chemin)),
    );
    phone(tester, brightness: brightness, textScale: textScale);
    const ecran = AnalysisScreen();
    await tester.pumpWidget(h.app(rtl ? const Directionality(textDirection: TextDirection.rtl, child: ecran) : ecran));
    await tester.pumpAndSettle();
  }

  Future<void> attendre(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> photographier(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Lire une ordonnance imprimée'));
    await tester.pumpAndSettle();
    expect(find.textContaining('l\'image ne quitte pas l\'appareil'), findsOneWidget);
    await tester.tap(find.text('Prendre une photo'));
    await tester.pump();
    await attendre(tester);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('lecture : une carte par médicament, marque identifiée retenue, DCI à choisir, image supprimée',
      (tester) async {
    await open(tester, lignesFictives);
    await photographier(tester);
    expect(find.byType(LectureScreen), findsOneWidget);
    expect(find.byType(DecoupageImage), findsNWidgets(3));
    expect(find.text('DOLIPRANE · 1G · COMPRIME'), findsOneWidget);
    expect(find.text('Identifié'), findsNWidgets(2)); // DOLIPRANE et le groupe amoxicilline
    expect(find.text('Écrit en DCI : choisissez le produit délivré.'), findsOneWidget);
    expect(find.text('À confirmer'), findsOneWidget); // « DOLIPRAN » : une lettre manque
    expect(find.text('Posologie lue : 1 cp 3 fois par jour pendant 5 jours'), findsOneWidget);
    expect(find.textContaining('Patient'), findsNothing); // l'en-tête n'est jamais affiché
    expect(find.text('Ajouter 1 médicament'), findsOneWidget);
    expect(File(images.single).existsSync(), isFalse);
  });

  testWidgets('DCI : le pharmacien choisit le produit délivré parmi les équivalents, puis ajoute', (tester) async {
    await open(tester, lignesFictives);
    await photographier(tester);
    await tap(tester, find.text('Choisir le produit').first);
    expect(find.text('Choisir le produit délivré'), findsOneWidget);
    expect(find.textContaining('équivalents'), findsOneWidget);
    await tap(tester, find.text('HICONCIL · 500MG · GELULE'));
    expect(find.text('Ajouter 2 médicaments'), findsOneWidget);
    await tap(tester, find.text('Ajouter 2 médicaments'));
    expect(find.byType(LectureScreen), findsNothing);
    expect(h.ordonnance.produits.map((p) => '${p.marque} ${p.dosage}'), ['DOLIPRANE 1G', 'HICONCIL 500MG']);
    expect(find.text('2 médicaments ajoutés à l\'ordonnance'), findsOneWidget);
  });

  testWidgets('décocher une ligne : elle n\'est pas ajoutée', (tester) async {
    await open(tester, lignesFictives);
    await photographier(tester);
    await tap(tester, find.byType(Checkbox).first);
    expect(find.text('Aucun médicament choisi'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Aucun médicament choisi')).onPressed, isNull);
  });

  testWidgets('aucun médicament reconnu : message et « Reprendre une photo »', (tester) async {
    await open(tester, lignesFictives.take(3).toList());
    await photographier(tester);
    expect(find.textContaining('Aucun médicament de la nomenclature'), findsOneWidget);
    expect(find.text('Reprendre une photo'), findsOneWidget);
  });

  testWidgets('échec de la lecture du texte : étape et message technique affichés, image supprimée', (tester) async {
    await open(tester, lignesFictives);
    h.lecture = ServiceLecture(
      lecteur: _LecteurEnPanne(),
      choisirImage: h.lecture.choisirImage,
      indexer: h.lecture.indexer,
    );
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.pumpAndSettle();
    await photographier(tester);
    expect(find.textContaining('La lecture a échoué'), findsOneWidget);
    expect(find.textContaining('texte · StateError'), findsOneWidget);
    expect(File(images.single).existsSync(), isFalse);
  });

  testWidgets('index en arrière-plan impossible : construit sur place, la lecture aboutit', (tester) async {
    await open(tester, lignesFictives);
    h.lecture = ServiceLecture(
      lecteur: FauxLecteur(lignesFictives),
      choisirImage: h.lecture.choisirImage,
      indexer: (_) async => throw StateError('isolat indisponible'),
    );
    await tester.pumpWidget(h.app(const AnalysisScreen()));
    await tester.pumpAndSettle();
    await photographier(tester);
    expect(find.byType(DecoupageImage), findsNWidgets(3));
  });

  group('captures', () {
    for (final b in Brightness.values) {
      testWidgets('golden validation ${b.name}', (tester) async {
        await open(tester, lignesFictives, brightness: b);
        await photographier(tester);
        await golden(tester, find.byType(LectureScreen), 'lecture_validation_${b.name}');
      });
    }

    testWidgets('golden validation droite à gauche', (tester) async {
      await open(tester, lignesFictives, rtl: true);
      await photographier(tester);
      await golden(tester, find.byType(LectureScreen), 'lecture_validation_rtl');
    });

    testWidgets('golden validation police 200 %', (tester) async {
      await open(tester, lignesFictives, textScale: 2);
      await photographier(tester);
      await golden(tester, find.byType(LectureScreen), 'lecture_validation_font200');
    });

    testWidgets('golden choix du produit délivré', (tester) async {
      await open(tester, lignesFictives);
      await photographier(tester);
      await tap(tester, find.text('Choisir le produit').first);
      await golden(tester, find.byType(MaterialApp), 'lecture_choix_light');
    });

    testWidgets('golden source', (tester) async {
      await open(tester, lignesFictives);
      await tester.tap(find.byTooltip('Lire une ordonnance imprimée'));
      await tester.pumpAndSettle();
      await golden(tester, find.byType(MaterialApp), 'lecture_source_light');
    });
  });
}

class _LecteurEnPanne implements LecteurTexte {
  @override
  Future<List<LigneTexte>> lire(String cheminImage) async => throw StateError('modèle de lecture absent');
}
