/// Implémentations sur le téléphone : lecture de texte Google ML Kit (modèle latin embarqué, hors connexion) et
/// choix de l'image (appareil photo ou galerie).
library;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'lecture.dart';
import 'service_lecture.dart';

class LecteurMlKit implements LecteurTexte {
  @override
  Future<List<LigneTexte>> lire(String cheminImage) async {
    final lecteur = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final texte = await lecteur.processImage(InputImage.fromFilePath(cheminImage));
      return [
        for (final bloc in texte.blocks)
          for (final ligne in bloc.lines) LigneTexte(ligne.text, ligne.boundingBox),
      ];
    } finally {
      await lecteur.close();
    }
  }
}

/// Image réduite à 2 400 pixels (lisible pour une ordonnance imprimée, rapide à lire) ; fichier temporaire.
Future<String?> choisirImageSurTelephone(SourceImage source) async {
  final f = await ImagePicker().pickImage(
    source: source == SourceImage.appareil ? ImageSource.camera : ImageSource.gallery,
    maxWidth: 2400,
    maxHeight: 2400,
    imageQuality: 90,
    requestFullMetadata: false,
  );
  return f?.path;
}

ServiceLecture serviceLectureTelephone() =>
    ServiceLecture(lecteur: LecteurMlKit(), choisirImage: choisirImageSurTelephone);
