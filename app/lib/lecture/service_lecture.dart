/// Service de lecture d'une ordonnance sur le téléphone : image → lignes de texte (ML Kit, hors connexion) →
/// lignes de prescription reconnues dans la nomenclature embarquée. Rien n'est envoyé ni enregistré.
library;

import 'dart:isolate';

import '../data/nomenclature_db.dart';
import 'index_nomenclature.dart';
import 'lecture.dart';

enum SourceImage { appareil, galerie }

/// Étape de la lecture qui a échoué, pour le diagnostic (le message ne contient jamais le texte lu).
enum EtapeLecture { image, texte, nomenclature }

class EchecLecture implements Exception {
  const EchecLecture(this.etape, this.cause);

  final EtapeLecture etape;
  final Object cause;

  @override
  String toString() => 'EchecLecture(${etape.name}): $cause';
}

/// Lecture du texte d'une image (implémentation ML Kit sur le téléphone ; faux lecteur dans les tests).
abstract class LecteurTexte {
  Future<List<LigneTexte>> lire(String cheminImage);
}

/// Index construit hors du fil de l'interface (quelques centaines de millisecondes sur 9 500 produits).
Future<IndexNomenclature> indexerEnTache(String cheminNomenclature) => Isolate.run(() {
      final db = NomenclatureDb.open(cheminNomenclature);
      try {
        return IndexNomenclature.depuis(db);
      } finally {
        db.close();
      }
    });

class ServiceLecture {
  ServiceLecture({required this.lecteur, required this.choisirImage, this.indexer = indexerEnTache});

  final LecteurTexte lecteur;

  /// Chemin d'une image temporaire, ou null si le pharmacien a annulé.
  final Future<String?> Function(SourceImage source) choisirImage;
  final Future<IndexNomenclature> Function(String cheminNomenclature) indexer;

  String? _chemin;
  Future<IndexNomenclature>? _index;

  /// Index de la nomenclature en cours, gardé tant qu'elle ne change pas (mise à jour mensuelle). S'il ne peut pas
  /// être construit en arrière-plan, il l'est sur place.
  Future<IndexNomenclature> index(NomenclatureDb db) {
    if (_chemin != db.path || _index == null) {
      _chemin = db.path;
      _index = _construire(db);
    }
    return _index!;
  }

  Future<IndexNomenclature> _construire(NomenclatureDb db) async {
    try {
      return await indexer(db.path);
    } catch (_) {
      return IndexNomenclature.depuis(db);
    }
  }

  /// Prépare l'index à l'avance (ouverture de la prise de vue).
  void preparer(NomenclatureDb db) => index(db).ignore();

  Future<List<LignePrescription>> lire(String cheminImage, NomenclatureDb db) async {
    final List<LigneTexte> lignes;
    try {
      lignes = await lecteur.lire(cheminImage);
    } catch (e) {
      throw EchecLecture(EtapeLecture.texte, e);
    }
    final IndexNomenclature idx;
    try {
      idx = await index(db);
    } catch (e) {
      _index = null;
      throw EchecLecture(EtapeLecture.nomenclature, e);
    }
    return lireOrdonnance(lignes, idx);
  }
}
