// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Synapse';

  @override
  String get searchHint => 'Rechercher un médicament';

  @override
  String get searchEmptyHelp => 'Marque, DCI, code DCI ou laboratoire';

  @override
  String noResults(String query) {
    return 'Aucun produit pour « $query »';
  }

  @override
  String get noResultsHelp => 'Vérifiez l\'orthographe ou cherchez par la DCI.';

  @override
  String nomenclatureVersion(String version) {
    return 'Nomenclature $version';
  }

  @override
  String get preparing => 'Préparation de la nomenclature…';

  @override
  String get statusActive => 'En vigueur';

  @override
  String get statusRetire => 'Retiré';

  @override
  String get statusNonRenouvele => 'Non renouvelé';

  @override
  String retiredOn(String date) {
    return 'Retiré le $date';
  }

  @override
  String get retiredUndated => 'Retiré de la nomenclature';

  @override
  String get notRenewed => 'Décision d\'enregistrement non renouvelée';

  @override
  String get listeI => 'Liste I';

  @override
  String get listeII => 'Liste II';

  @override
  String get stupefiant => 'Stupéfiant';

  @override
  String get unclassified => 'Non classé';

  @override
  String get activeEquivalents => 'Équivalents en vigueur — même dosage';

  @override
  String get noActiveEquivalent =>
      'Aucun équivalent en vigueur de même dosage dans la nomenclature.';

  @override
  String get sameDosage => 'Même dosage';

  @override
  String get otherDosages => 'Autres dosages';

  @override
  String get noEquivalent => 'Aucun autre produit de même code DCI.';

  @override
  String get information => 'Informations';

  @override
  String get fieldDci => 'DCI';

  @override
  String get fieldCodeDci => 'Code DCI';

  @override
  String get fieldPackaging => 'Conditionnement';

  @override
  String get fieldListe => 'Liste';

  @override
  String get fieldType => 'Type';

  @override
  String get fieldOrigin => 'Origine';

  @override
  String get fieldLab => 'Laboratoire';

  @override
  String get fieldAvailability => 'Disponibilité';

  @override
  String get fieldRegistration => 'N° d\'enregistrement';

  @override
  String get typeGE => 'Générique';

  @override
  String get typeRE => 'Référence';

  @override
  String get typeBIO => 'Biologique';

  @override
  String get originLocal => 'Fabriqué localement';

  @override
  String get originImported => 'Importé';

  @override
  String get availHospital => 'Hôpital';

  @override
  String get availPharmacy => 'Officine';

  @override
  String get availBoth => 'Hôpital et officine';

  @override
  String sourceFooter(String version) {
    return 'Source : nomenclature nationale des produits pharmaceutiques, version $version.';
  }

  @override
  String get productGoneTitle => 'Produit introuvable';

  @override
  String productGone(String version) {
    return 'Ce produit ne figure plus dans la nomenclature $version.';
  }

  @override
  String get about => 'À propos et mises à jour';

  @override
  String get aboutVersion => 'Version installée';

  @override
  String get aboutReference => 'Arrêtée au';

  @override
  String get aboutProducts => 'Produits';

  @override
  String get aboutPublished => 'Publiée le';

  @override
  String get aboutLastCheck => 'Dernière vérification';

  @override
  String get neverChecked => 'Pas encore vérifiée';

  @override
  String get checkNow => 'Vérifier maintenant';

  @override
  String updateDone(String version) {
    return 'Nomenclature mise à jour : $version';
  }

  @override
  String updateFailed(String error) {
    return 'Échec de la mise à jour : $error. La nomenclature installée reste utilisée.';
  }

  @override
  String get updateDisabled =>
      'Mises à jour désactivées : aucune adresse de manifeste.';

  @override
  String get waitingForWifi => 'En attente d\'une connexion Wi-Fi.';

  @override
  String get upToDate => 'La nomenclature est à jour.';

  @override
  String get manifestUrl => 'Adresse du manifeste';

  @override
  String get manifestUrlHelp => 'https://… (laisser vide pour désactiver)';

  @override
  String get manifestUrlInvalid => 'Adresse https:// attendue';

  @override
  String get save => 'Enregistrer';

  @override
  String get saved => 'Adresse enregistrée';

  @override
  String get disclaimer =>
      'Synapse est un outil d\'aide à la dispensation. La décision reste au pharmacien.';

  @override
  String get back => 'Retour';

  @override
  String get dosageUnknown => 'Dosage non précisé';

  @override
  String get startupFailed =>
      'Impossible de préparer la nomenclature sur ce téléphone.';

  @override
  String get retry => 'Réessayer';

  @override
  String get navHome => 'Accueil';

  @override
  String get navSearch => 'Recherche';

  @override
  String get navAnalysis => 'Analyse';

  @override
  String get navAxone => 'Axone';

  @override
  String get navAbout => 'À propos';

  @override
  String get comingSoon => 'Bientôt disponible';

  @override
  String get serverTitle => 'Serveur d\'analyse';

  @override
  String get serverNotConfigured =>
      'Non configuré : l\'analyse des interactions est indisponible.';

  @override
  String get serverKeySaved => 'Clé enregistrée sur ce téléphone';

  @override
  String get serverAddress => 'Adresse du serveur';

  @override
  String get serverAddressHelp =>
      'https://domaine/chemin, ou http://192.168.… sur le réseau local';

  @override
  String get serverAddressInvalid =>
      'Adresse invalide (ex. https://mahaya.ddns.me/synapse)';

  @override
  String get serverAddressHttpPublic =>
      'http:// seulement sur le réseau local (192.168.…, 10.…) ; sinon https://';

  @override
  String get serverKey => 'Clé d\'accès';

  @override
  String get serverKeyHelp => 'Fournie par l\'administrateur du serveur';

  @override
  String get serverKeyReplace => 'Clé enregistrée : saisir pour la remplacer';

  @override
  String get serverSave => 'Enregistrer le serveur';

  @override
  String get serverSaved => 'Serveur enregistré';

  @override
  String get serverDeleteKey => 'Supprimer la clé';

  @override
  String get serverTest => 'Tester la connexion';

  @override
  String serverTestOk(String nomenclature, String vidal, String livraison) {
    return 'Connexion réussie. Nomenclature du serveur : $nomenclature ; VIDAL $vidal (livraison $livraison).';
  }

  @override
  String get apiNotConfigured => 'Renseignez l\'adresse et la clé du serveur.';

  @override
  String get apiUnreachable =>
      'Serveur injoignable. Vérifiez le Wi-Fi et l\'adresse.';

  @override
  String get apiTimeout => 'Le serveur ne répond pas (délai dépassé).';

  @override
  String get apiUnauthorized => 'Clé d\'accès refusée par le serveur.';

  @override
  String get apiServer => 'Erreur du serveur. Réessayez plus tard.';

  @override
  String get apiInvalidResponse => 'Réponse inattendue du serveur.';

  @override
  String get tabOrdonnance => 'Ordonnance';

  @override
  String get tabInteractions => 'Interactions';

  @override
  String get tabEffets => 'Effets indésirables';

  @override
  String medicamentsCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n médicaments',
      one: '1 médicament',
    );
    return '$_temp0';
  }

  @override
  String alertesCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n alertes',
      one: '1 alerte',
      zero: 'aucune alerte',
    );
    return '$_temp0';
  }

  @override
  String get ordonnanceEmpty => 'Aucun médicament';

  @override
  String get ordonnanceEmptyText =>
      'Ajoutez au moins deux médicaments de l\'ordonnance pour vérifier leurs interactions.';

  @override
  String get addMedicine => 'Ajouter un médicament';

  @override
  String get addMedicineHint => 'Marque, DCI ou labo';

  @override
  String get photoSoon => 'Lire une ordonnance imprimée';

  @override
  String get photoSoonNote =>
      'Bientôt : photographiez l\'ordonnance, les médicaments sont reconnus pour vous, à vérifier avant l\'analyse.';

  @override
  String get ordonnanceList => 'Médicaments de l\'ordonnance';

  @override
  String get swipeToRemove => 'Glisser pour retirer';

  @override
  String get addSecond =>
      'Ajoutez un deuxième médicament pour vérifier les interactions.';

  @override
  String get seeInteractions => 'Voir les interactions';

  @override
  String get removeFromAnalysis => 'Retirer de l\'analyse';

  @override
  String get removeShort => 'Retirer';

  @override
  String removedFromAnalysis(String marque) {
    return '$marque retiré de l\'analyse';
  }

  @override
  String get undo => 'Annuler';

  @override
  String get clearOrdonnance => 'Vider l\'ordonnance';

  @override
  String get clearOrdonnanceTitle => 'Vider l\'ordonnance ?';

  @override
  String clearOrdonnanceBody(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Les $n médicaments seront retirés.',
      one: 'Le médicament sera retiré.',
    );
    return '$_temp0';
  }

  @override
  String get keep => 'Garder';

  @override
  String get clear => 'Vider';

  @override
  String get nonVerifAucune => 'Interactions non vérifiables · absent de VIDAL';

  @override
  String nonVerifPartielle(String manquants) {
    return 'Vérifié en partie · absent de VIDAL : $manquants';
  }

  @override
  String get nonVerifLiaison =>
      'Interactions non vérifiées · correspondance à vérifier';

  @override
  String nonVerifAutre(String raison) {
    return 'Interactions non vérifiables · $raison';
  }

  @override
  String get inconnuServeur => 'Non vérifié · inconnu du serveur';

  @override
  String get analysisRunning => 'Analyse en cours…';

  @override
  String get effetsSoon =>
      'Les effets indésirables des médicaments seront affichés dans une prochaine version.';

  @override
  String addProduct(String marque) {
    return 'Ajouter $marque';
  }

  @override
  String addProductRetired(String marque) {
    return 'Ajouter $marque (retiré)';
  }

  @override
  String get added => 'Ajouté';

  @override
  String addedSnack(String marque) {
    return '$marque ajouté';
  }

  @override
  String get seeAnalysis => 'Voir l\'analyse';

  @override
  String get close => 'Fermer';

  @override
  String get done => 'Terminé';

  @override
  String doneCount(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Terminé · $n médicaments',
      one: 'Terminé · 1 médicament',
    );
    return '$_temp0';
  }

  @override
  String alreadyInAnalysis(String marque) {
    return '$marque est déjà dans l\'analyse';
  }

  @override
  String get ordonnanceFull => 'Analyse limitée à 30 médicaments au plus.';

  @override
  String retiredSheetTitle(String marque) {
    return '$marque est retiré';
  }

  @override
  String addInstead(String marque) {
    return 'Ajouter $marque à la place';
  }

  @override
  String get addShort => 'Ajouter';

  @override
  String addAnyway(String marque) {
    return 'Ajouter $marque quand même';
  }

  @override
  String addToAnalysis(String marque) {
    return 'Ajouter $marque à l\'analyse';
  }

  @override
  String addRetiredToAnalysis(String marque) {
    return 'Ajouter $marque (retiré) à l\'analyse';
  }

  @override
  String codeDciLabel(String code) {
    return 'code DCI $code';
  }

  @override
  String get niveauCi => 'Contre-indication';

  @override
  String get niveauAd => 'Association déconseillée';

  @override
  String get niveauPe => 'Précaution d\'emploi';

  @override
  String get niveauApc => 'À prendre en compte';

  @override
  String get niveauIncertain => 'Incertain';

  @override
  String get niveauAdCourt => 'Déconseillée';

  @override
  String groupeCi(int n) {
    return 'Contre-indications ($n)';
  }

  @override
  String groupeAd(int n) {
    return 'Associations déconseillées ($n)';
  }

  @override
  String groupePe(int n) {
    return 'Précautions d\'emploi ($n)';
  }

  @override
  String groupeApc(int n) {
    return 'À prendre en compte ($n)';
  }

  @override
  String groupeIncertain(int n) {
    return 'Incertain ($n)';
  }

  @override
  String get filtrerGravite => 'Filtrer par gravité';

  @override
  String get filtreAide =>
      'Touchez un niveau pour n\'afficher que celui-ci (niveaux à 0 grisés).';

  @override
  String niveauCompte(String niveau, int n) {
    return '$niveau : $n';
  }

  @override
  String ciBandeau(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n contre-indications',
      one: '1 contre-indication',
    );
    return '$_temp0';
  }

  @override
  String ciATraiter(String couple) {
    return '$couple — à traiter avant la délivrance';
  }

  @override
  String ciAutres(String couple, int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n autres',
      one: '1 autre',
    );
    return '$couple et $_temp0 — à traiter avant la délivrance';
  }

  @override
  String couple(String a, String b) {
    return '$a × $b';
  }

  @override
  String voirDetail(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Voir le détail des $n alertes',
      one: 'Voir le détail de 1 alerte',
    );
    return '$_temp0';
  }

  @override
  String get diagrammeLegende =>
      'Couleur = niveau le plus grave du couple · touchez le diagramme pour le détail';

  @override
  String get diagrammeVide => 'Aucune alerte de ce niveau.';

  @override
  String diagrammeSemantique(String description) {
    return 'Diagramme : $description';
  }

  @override
  String diagrammePaire(String a, String b, String niveaux) {
    return '$a et $b : $niveaux';
  }

  @override
  String get nonVerifiableCourt => 'non vérifiable';

  @override
  String listeAuLieuDiagramme(int n) {
    return '$n médicaments : liste à la place du diagramme (au-delà de 8, le cercle devient illisible).';
  }

  @override
  String get aucuneInteraction => 'Aucune interaction trouvée';

  @override
  String get aucuneInteractionTexte =>
      'Aucune interaction n\'a été trouvée entre les médicaments de l\'ordonnance.';

  @override
  String get aucuneInteractionVerifies =>
      'Aucune interaction trouvée entre les médicaments vérifiés';

  @override
  String get absenceAlerte =>
      'L\'absence d\'alerte ne veut pas dire absence d\'interaction.';

  @override
  String get noteAucune => 'interactions non vérifiables (absent de VIDAL).';

  @override
  String notePartielle(String manquants) {
    return 'vérifié en partie ($manquants absent de VIDAL).';
  }

  @override
  String get noteLiaison =>
      'interactions non vérifiées (correspondance à vérifier).';

  @override
  String noteAutre(String raison) {
    return 'interactions non vérifiables ($raison).';
  }

  @override
  String get noteInconnu => 'non vérifié (inconnu du serveur).';

  @override
  String get interactionsVideTitre => 'Pas encore d\'interactions à vérifier';

  @override
  String get interactionsVideTexte =>
      'Ajoutez au moins deux médicaments à l\'ordonnance pour vérifier leurs interactions.';

  @override
  String get photoBientot => 'Photo d\'ordonnance imprimée';

  @override
  String alertesTitre(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n alertes',
      one: '1 alerte',
    );
    return '$_temp0';
  }

  @override
  String get niveauxAffiches => 'Niveaux affichés :';

  @override
  String get tousModifier => 'Tous · modifier';

  @override
  String niveauModifier(String niveau) {
    return '$niveau · modifier';
  }

  @override
  String get risque => 'Risque';

  @override
  String get conduite => 'Conduite à tenir';

  @override
  String get lireSuite => 'Lire la suite';

  @override
  String get reduire => 'Réduire';

  @override
  String get prisEnCompte => 'J\'ai pris en compte';

  @override
  String get liaisonAVerifier => 'Correspondance du produit à vérifier';

  @override
  String nonVerifies(int n) {
    return 'Non vérifiés ($n)';
  }

  @override
  String ficheDe(String marque) {
    return 'Fiche de $marque';
  }

  @override
  String get analyseIndisponible =>
      'L\'analyse a changé : revenez à la synthèse.';

  @override
  String get verifieEnPartieCourt => 'vérifié en partie';

  @override
  String get ficheComplete => 'Fiche complète';

  @override
  String get dansCetteOrdonnance => 'Dans cette ordonnance';

  @override
  String get effetsBientot =>
      'Effets indésirables VIDAL par appareil : onglet « Effets indésirables » de l\'analyse, en choisissant ce médicament.';

  @override
  String get pasDansOrdonnance =>
      'Ce médicament n\'est plus dans l\'ordonnance.';

  @override
  String get aucuneAvecAutres =>
      'Aucune interaction avec les autres médicaments de l\'ordonnance.';

  @override
  String get aucuneAvecVerifies =>
      'Aucune interaction trouvée avec les médicaments vérifiés.';

  @override
  String niveauAvec(String niveau, String autre) {
    return '$niveau avec $autre';
  }

  @override
  String get homeSearch => 'Marque, DCI ou laboratoire';

  @override
  String get essentiels => 'Les essentiels';

  @override
  String get tuileAnalyse => 'Analyser une ordonnance';

  @override
  String get tuileAnalyseSous => 'Interactions entre médicaments';

  @override
  String get tuileEquivalents => 'Équivalents marque / DCI';

  @override
  String get tuileEquivalentsSous => 'Même code DCI, même dosage';

  @override
  String get tuilePhoto => 'Photo d\'ordonnance';

  @override
  String get tuilePhotoSous => 'Imprimée, lue sur le téléphone';

  @override
  String get tuileRetraits => 'Retirés et non renouvelés';

  @override
  String get tuileRetraitsSous => 'Avec leurs équivalents';

  @override
  String get donneesAJour => 'Données à jour';

  @override
  String get donneesInstallees => 'Données installées';

  @override
  String donneesDetail(String version, String produits) {
    return 'Nomenclature $version · $produits produits';
  }

  @override
  String segmentRetires(String n) {
    return 'Retirés · $n';
  }

  @override
  String segmentNonRenouveles(String n) {
    return 'Non renouvelés · $n';
  }

  @override
  String get retraitsAide =>
      'Touchez un produit pour voir ses équivalents en vigueur.';

  @override
  String get axoneOpenFiche => 'Voir dans la fiche';

  @override
  String axoneSourceLink(int n, String marques, String rubrique) {
    return 'Référence $n : $marques, $rubrique. Ouvrir la fiche VIDAL.';
  }

  @override
  String ficheVidalTitle(String marques) {
    return 'Fiche VIDAL · $marques';
  }

  @override
  String get ficheVidalCited => 'Passage cité';

  @override
  String axoneNoFiche(String marques) {
    return 'Pas de fiche VIDAL pour : $marques';
  }

  @override
  String niveauRisque(String niveau) {
    return 'Niveau $niveau';
  }

  @override
  String get axoneTitle => 'Axone';

  @override
  String get axoneAsk => 'Demander à Axone';

  @override
  String get axoneAskSub =>
      'L\'assistant qui répond à partir des fiches VIDAL de ces médicaments';

  @override
  String get axoneNew => 'Nouvelle conversation';

  @override
  String get axoneScopeNone =>
      'Pas d\'ordonnance en cours : nommez le médicament dans votre question.';

  @override
  String axoneScopeOrdonnance(String marques) {
    return 'Ordonnance en cours : $marques';
  }

  @override
  String get axoneHello => 'Bonjour, je suis Axone';

  @override
  String get axoneIntro =>
      'Je réponds à vos questions à partir des fiches VIDAL des médicaments de l\'ordonnance en cours ou de ceux que vous nommez. Chaque information renvoie au passage cité de la fiche.';

  @override
  String get axoneSuggestions => 'Pour commencer';

  @override
  String get axoneSuggestGrossesse => 'Grossesse et allaitement ?';

  @override
  String get axoneSuggestPosologie => 'Posologie chez l\'adulte ?';

  @override
  String get axoneSuggestEffets => 'Effets indésirables fréquents ?';

  @override
  String get axoneSuggestRein => 'Insuffisance rénale ?';

  @override
  String get axoneYou => 'Vous';

  @override
  String get axoneExtractsOnly =>
      'Je n\'ai pas pu rédiger de réponse vérifiée à partir des fiches. Ces rubriques VIDAL traitent du sujet :';

  @override
  String get axoneNotFound =>
      'Je ne trouve pas cette information dans les fiches VIDAL.';

  @override
  String get axoneCheck =>
      'Touchez un numéro pour lire le passage dans la fiche VIDAL.';

  @override
  String get axoneThinking => 'Axone consulte les fiches VIDAL…';

  @override
  String get axoneHint => 'Votre question à Axone';

  @override
  String get axoneSend => 'Envoyer';

  @override
  String get axonePrivacy =>
      'Sans nom ni donnée du patient · réponses tirées de VIDAL : la décision reste au pharmacien.';

  @override
  String get effetsVideTitre => 'Pas encore d\'effets indésirables à afficher';

  @override
  String get effetsVideTexte =>
      'Ajoutez un médicament à l\'ordonnance pour voir ses effets indésirables, rangés par appareil.';

  @override
  String get effetsChargement => 'Recherche des effets indésirables…';

  @override
  String get effetsPortee => 'Médicaments';

  @override
  String get effetsTouteOrdonnance => 'Toute l\'ordonnance';

  @override
  String get effetsFiltreFrequence => 'Filtrer par fréquence';

  @override
  String get effetsNonPrecisee => 'Non précisée';

  @override
  String get effetsParAppareil => 'Par appareil';

  @override
  String get effetsTri => 'Trier les appareils';

  @override
  String get effetsTriNombre => 'Nombre';

  @override
  String get effetsTriNom => 'A–Z';

  @override
  String effetsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count effets',
      one: '1 effet',
    );
    return '$_temp0';
  }

  @override
  String effetsTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count effets indésirables',
      one: '1 effet indésirable',
      zero: 'Aucun effet',
    );
    return '$_temp0';
  }

  @override
  String get effetsCommuns => 'Effets communs à plusieurs médicaments';

  @override
  String effetsCommunsTous(int count) {
    return 'Afficher les $count';
  }

  @override
  String get effetsAucunFiltre => 'Aucun effet indésirable à cette fréquence.';

  @override
  String get effetsEffacerFiltre => 'Effacer le filtre';

  @override
  String effetsSansDonnees(String marque) {
    return '$marque : effets indésirables absents de VIDAL — consulter la notice.';
  }

  @override
  String effetsLiaison(String marque) {
    return '$marque : correspondance VIDAL à vérifier.';
  }

  @override
  String effetsInconnus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count médicaments inconnus du serveur : leurs effets ne sont pas affichés.',
      one: '1 médicament inconnu du serveur : ses effets ne sont pas affichés.',
    );
    return '$_temp0';
  }

  @override
  String get effetsSourceRcp => 'fréquences issues des RCP';

  @override
  String effetsAppareilTitre(String appareil, int count) {
    return '$appareil · $count';
  }

  @override
  String effetsCitation(String marque, String frequence) {
    return '$marque : $frequence';
  }

  @override
  String get axoneReferences => 'Références';

  @override
  String axoneRetirees(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count phrases non vérifiables contre les fiches ont été retirées.',
      one: '1 phrase non vérifiable contre les fiches a été retirée.',
    );
    return '$_temp0';
  }

  @override
  String get axoneSansRedaction =>
      'Rédaction indisponible sur le serveur : références seules.';

  @override
  String get lectureSourceTitre => 'Lire une ordonnance imprimée';

  @override
  String get lecturePhoto => 'Prendre une photo';

  @override
  String get lectureGalerie => 'Choisir une image';

  @override
  String get lectureConfidentialite =>
      'Lue sur le téléphone : l\'image ne quitte pas l\'appareil et n\'est pas conservée.';

  @override
  String get lectureConseil =>
      'Ordonnance imprimée, à plat, bien éclairée, cadrée sur les médicaments.';

  @override
  String get lectureTitre => 'Ordonnance lue';

  @override
  String get lectureEnCours => 'Lecture de l\'ordonnance…';

  @override
  String get lectureEchec =>
      'La lecture a échoué. Reprenez la photo, bien à plat et éclairée.';

  @override
  String get lectureAucune =>
      'Aucun médicament de la nomenclature n\'a été reconnu. Reprenez la photo ou ajoutez les médicaments par la recherche.';

  @override
  String get lectureReprendre => 'Reprendre une photo';

  @override
  String get lectureVerifier =>
      'Comparez chaque ligne à l\'image avant de l\'ajouter.';

  @override
  String get lectureIdentifiee => 'Identifié';

  @override
  String get lectureAConfirmer => 'À confirmer';

  @override
  String lectureLu(String texte) {
    return 'Lu : $texte';
  }

  @override
  String lecturePosologie(String texte) {
    return 'Posologie lue : $texte';
  }

  @override
  String get lectureDci => 'Écrit en DCI : choisissez le produit délivré.';

  @override
  String get lectureDosageIncoherent =>
      'Le dosage lu n\'existe pas pour ce médicament.';

  @override
  String get lectureFormeIncoherente =>
      'La forme lue n\'existe pas pour ce médicament.';

  @override
  String get lectureChoisir => 'Choisir le produit';

  @override
  String get lectureChanger => 'Changer';

  @override
  String lectureRetenir(String produit) {
    return 'Ajouter $produit';
  }

  @override
  String get lectureChoixTitre => 'Choisir le produit délivré';

  @override
  String lectureGroupe(String nom, String dosage, String forme) {
    return '$nom $dosage · $forme : équivalents';
  }

  @override
  String lectureAjouter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ajouter $count médicaments',
      one: 'Ajouter 1 médicament',
      zero: 'Aucun médicament choisi',
    );
    return '$_temp0';
  }

  @override
  String lectureAjoutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count médicaments ajoutés à l\'ordonnance',
      one: '1 médicament ajouté à l\'ordonnance',
      zero: 'Aucun médicament ajouté',
    );
    return '$_temp0';
  }

  @override
  String get lectureDetail => 'Détail technique (à transmettre) :';

  @override
  String get tabConseils => 'Conseils';

  @override
  String get conseilsVideTitre => 'Pas encore de conseils à afficher';

  @override
  String get conseilsVideTexte =>
      'Ajoutez un médicament à l\'ordonnance pour voir les conseils à donner au patient.';

  @override
  String get conseilsChargement => 'Recherche des conseils…';

  @override
  String get conseilsAValider =>
      'Conseils générés à partir de VIDAL, à valider : vérifiez-les avant de les transmettre au patient.';

  @override
  String get conseilsLangue => 'Langue des conseils';

  @override
  String get conseilsFrancais => 'Français';

  @override
  String get conseilsArabe => 'العربية';

  @override
  String get conseilsAucun => 'Pas de conseil VIDAL pour ce médicament.';

  @override
  String conseilsInconnus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count médicaments inconnus du serveur : sans conseil.',
      one: '1 médicament inconnu du serveur : sans conseil.',
    );
    return '$_temp0';
  }

  @override
  String conseilsSource(int n, String rubrique) {
    return 'Source $n : $rubrique. Ouvrir la fiche VIDAL.';
  }

  @override
  String get themePrise => 'Prise';

  @override
  String get themeInformation => 'Information';

  @override
  String get themeMesures => 'Mesures';

  @override
  String get themeAlimentation => 'Alimentation';

  @override
  String get themeConduite => 'Conduite';

  @override
  String get themeSoleil => 'Soleil';

  @override
  String get themeAlerte => 'Signes d\'alerte';

  @override
  String get themeSurveillance => 'Surveillance';

  @override
  String get themeGrossesse => 'Grossesse';
}
