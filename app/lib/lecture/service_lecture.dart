/// Service de lecture d'une ordonnance sur le téléphone : image → lignes de texte (ML Kit, hors connexion) →
/// lignes de prescription reconnues dans la nomenclature embarquée. Rien n'est envoyé ni enregistré.
library;

import 'dart:isolate';

import '../data/nomenclature_db.dart';
import 'index_nomenclature.dart';
import 'lecture.dart';

enum SourceImage { appareil, galerie }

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

  /// Index de la nomenclature en cours, gardé tant qu'elle ne change pas (mise à jour mensuelle).
  Future<IndexNomenclature> index(NomenclatureDb db) {
    if (_chemin != db.path || _index == null) {
      _chemin = db.path;
      _index = indexer(db.path);
      _index!.catchError((_) {
        _index = null; // nouvel essai à la prochaine lecture
        return IndexNomenclature(const []);
      });
    }
    return _index!;
  }

  /// Prépare l'index à l'avance (ouverture de la prise de vue).
  void preparer(NomenclatureDb db) => index(db).ignore();

  Future<List<LignePrescription>> lire(String cheminImage, NomenclatureDb db) async {
    final lignes = await lecteur.lire(cheminImage);
    return lireOrdonnance(lignes, await index(db));
  }
}
