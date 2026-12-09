import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('fr')];

  /// No description provided for @appTitle.
  ///
  /// In fr, this message translates to:
  /// **'Synapse'**
  String get appTitle;

  /// No description provided for @searchHint.
  ///
  /// In fr, this message translates to:
  /// **'Rechercher un médicament'**
  String get searchHint;

  /// No description provided for @searchEmptyHelp.
  ///
  /// In fr, this message translates to:
  /// **'Marque, DCI, code DCI ou laboratoire'**
  String get searchEmptyHelp;

  /// No description provided for @noResults.
  ///
  /// In fr, this message translates to:
  /// **'Aucun produit pour « {query} »'**
  String noResults(String query);

  /// No description provided for @noResultsHelp.
  ///
  /// In fr, this message translates to:
  /// **'Vérifiez l\'orthographe ou cherchez par la DCI.'**
  String get noResultsHelp;

  /// No description provided for @nomenclatureVersion.
  ///
  /// In fr, this message translates to:
  /// **'Nomenclature {version}'**
  String nomenclatureVersion(String version);

  /// No description provided for @preparing.
  ///
  /// In fr, this message translates to:
  /// **'Préparation de la nomenclature…'**
  String get preparing;

  /// No description provided for @statusActive.
  ///
  /// In fr, this message translates to:
  /// **'En vigueur'**
  String get statusActive;

  /// No description provided for @statusRetire.
  ///
  /// In fr, this message translates to:
  /// **'Retiré'**
  String get statusRetire;

  /// No description provided for @statusNonRenouvele.
  ///
  /// In fr, this message translates to:
  /// **'Non renouvelé'**
  String get statusNonRenouvele;

  /// No description provided for @retiredOn.
  ///
  /// In fr, this message translates to:
  /// **'Retiré le {date}'**
  String retiredOn(String date);

  /// No description provided for @retiredUndated.
  ///
  /// In fr, this message translates to:
  /// **'Retiré de la nomenclature'**
  String get retiredUndated;

  /// No description provided for @notRenewed.
  ///
  /// In fr, this message translates to:
  /// **'Décision d\'enregistrement non renouvelée'**
  String get notRenewed;

  /// No description provided for @listeI.
  ///
  /// In fr, this message translates to:
  /// **'Liste I'**
  String get listeI;

  /// No description provided for @listeII.
  ///
  /// In fr, this message translates to:
  /// **'Liste II'**
  String get listeII;

  /// No description provided for @stupefiant.
  ///
  /// In fr, this message translates to:
  /// **'Stupéfiant'**
  String get stupefiant;

  /// No description provided for @unclassified.
  ///
  /// In fr, this message translates to:
  /// **'Non classé'**
  String get unclassified;

  /// No description provided for @activeEquivalents.
  ///
  /// In fr, this message translates to:
  /// **'Équivalents en vigueur — même dosage'**
  String get activeEquivalents;

  /// No description provided for @noActiveEquivalent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun équivalent en vigueur de même dosage dans la nomenclature.'**
  String get noActiveEquivalent;

  /// No description provided for @sameDosage.
  ///
  /// In fr, this message translates to:
  /// **'Même dosage'**
  String get sameDosage;

  /// No description provided for @otherDosages.
  ///
  /// In fr, this message translates to:
  /// **'Autres dosages'**
  String get otherDosages;

  /// No description provided for @noEquivalent.
  ///
  /// In fr, this message translates to:
  /// **'Aucun autre produit de même code DCI.'**
  String get noEquivalent;

  /// No description provided for @information.
  ///
  /// In fr, this message translates to:
  /// **'Informations'**
  String get information;

  /// No description provided for @fieldDci.
  ///
  /// In fr, this message translates to:
  /// **'DCI'**
  String get fieldDci;

  /// No description provided for @fieldCodeDci.
  ///
  /// In fr, this message translates to:
  /// **'Code DCI'**
  String get fieldCodeDci;

  /// No description provided for @fieldPackaging.
  ///
  /// In fr, this message translates to:
  /// **'Conditionnement'**
  String get fieldPackaging;

  /// No description provided for @fieldListe.
  ///
  /// In fr, this message translates to:
  /// **'Liste'**
  String get fieldListe;

  /// No description provided for @fieldType.
  ///
  /// In fr, this message translates to:
  /// **'Type'**
  String get fieldType;

  /// No description provided for @fieldOrigin.
  ///
  /// In fr, this message translates to:
  /// **'Origine'**
  String get fieldOrigin;

  /// No description provided for @fieldLab.
  ///
  /// In fr, this message translates to:
  /// **'Laboratoire'**
  String get fieldLab;

  /// No description provided for @fieldAvailability.
  ///
  /// In fr, this message translates to:
  /// **'Disponibilité'**
  String get fieldAvailability;

  /// No description provided for @fieldRegistration.
  ///
  /// In fr, this message translates to:
  /// **'N° d\'enregistrement'**
  String get fieldRegistration;

  /// No description provided for @typeGE.
  ///
  /// In fr, this message translates to:
  /// **'Générique'**
  String get typeGE;

  /// No description provided for @typeRE.
  ///
  /// In fr, this message translates to:
  /// **'Référence'**
  String get typeRE;

  /// No description provided for @typeBIO.
  ///
  /// In fr, this message translates to:
  /// **'Biologique'**
  String get typeBIO;

  /// No description provided for @originLocal.
  ///
  /// In fr, this message translates to:
  /// **'Fabriqué localement'**
  String get originLocal;

  /// No description provided for @originImported.
  ///
  /// In fr, this message translates to:
  /// **'Importé'**
  String get originImported;

  /// No description provided for @availHospital.
  ///
  /// In fr, this message translates to:
  /// **'Hôpital'**
  String get availHospital;

  /// No description provided for @availPharmacy.
  ///
  /// In fr, this message translates to:
  /// **'Officine'**
  String get availPharmacy;

  /// No description provided for @availBoth.
  ///
  /// In fr, this message translates to:
  /// **'Hôpital et officine'**
  String get availBoth;

  /// No description provided for @sourceFooter.
  ///
  /// In fr, this message translates to:
  /// **'Source : nomenclature nationale des produits pharmaceutiques, version {version}.'**
  String sourceFooter(String version);

  /// No description provided for @productGoneTitle.
  ///
  /// In fr, this message translates to:
  /// **'Produit introuvable'**
  String get productGoneTitle;

  /// No description provided for @productGone.
  ///
  /// In fr, this message translates to:
  /// **'Ce produit ne figure plus dans la nomenclature {version}.'**
  String productGone(String version);

  /// No description provided for @about.
  ///
  /// In fr, this message translates to:
  /// **'À propos et mises à jour'**
  String get about;

  /// No description provided for @aboutVersion.
  ///
  /// In fr, this message translates to:
  /// **'Version installée'**
  String get aboutVersion;

  /// No description provided for @aboutReference.
  ///
  /// In fr, this message translates to:
  /// **'Arrêtée au'**
  String get aboutReference;

  /// No description provided for @aboutProducts.
  ///
  /// In fr, this message translates to:
  /// **'Produits'**
  String get aboutProducts;

  /// No description provided for @aboutPublished.
  ///
  /// In fr, this message translates to:
  /// **'Publiée le'**
  String get aboutPublished;

  /// No description provided for @aboutLastCheck.
  ///
  /// In fr, this message translates to:
  /// **'Dernière vérification'**
  String get aboutLastCheck;

  /// No description provided for @neverChecked.
  ///
  /// In fr, this message translates to:
  /// **'Pas encore vérifiée'**
  String get neverChecked;

  /// No description provided for @checkNow.
  ///
  /// In fr, this message translates to:
  /// **'Vérifier maintenant'**
  String get checkNow;

  /// No description provided for @updateDone.
  ///
  /// In fr, this message translates to:
  /// **'Nomenclature mise à jour : {version}'**
  String updateDone(String version);

  /// No description provided for @updateFailed.
  ///
  /// In fr, this message translates to:
  /// **'Échec de la mise à jour : {error}. La nomenclature installée reste utilisée.'**
  String updateFailed(String error);

  /// No description provided for @updateDisabled.
  ///
  /// In fr, this message translates to:
  /// **'Mises à jour désactivées : aucune adresse de manifeste.'**
  String get updateDisabled;

  /// No description provided for @waitingForWifi.
  ///
  /// In fr, this message translates to:
  /// **'En attente d\'une connexion Wi-Fi.'**
  String get waitingForWifi;

  /// No description provided for @upToDate.
  ///
  /// In fr, this message translates to:
  /// **'La nomenclature est à jour.'**
  String get upToDate;

  /// No description provided for @manifestUrl.
  ///
  /// In fr, this message translates to:
  /// **'Adresse du manifeste'**
  String get manifestUrl;

  /// No description provided for @manifestUrlHelp.
  ///
  /// In fr, this message translates to:
  /// **'https://… (laisser vide pour désactiver)'**
  String get manifestUrlHelp;

  /// No description provided for @manifestUrlInvalid.
  ///
  /// In fr, this message translates to:
  /// **'Adresse https:// attendue'**
  String get manifestUrlInvalid;

  /// No description provided for @save.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get save;

  /// No description provided for @saved.
  ///
  /// In fr, this message translates to:
  /// **'Adresse enregistrée'**
  String get saved;

  /// No description provided for @disclaimer.
  ///
  /// In fr, this message translates to:
  /// **'Synapse est un outil d\'aide à la dispensation. La décision reste au pharmacien.'**
  String get disclaimer;

  /// No description provided for @back.
  ///
  /// In fr, this message translates to:
  /// **'Retour'**
  String get back;

  /// No description provided for @dosageUnknown.
  ///
  /// In fr, this message translates to:
  /// **'Dosage non précisé'**
  String get dosageUnknown;

  /// No description provided for @startupFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de préparer la nomenclature sur ce téléphone.'**
  String get startupFailed;

  /// No description provided for @retry.
  ///
  /// In fr, this message translates to:
  /// **'Réessayer'**
  String get retry;

  /// No description provided for @navHome.
  ///
  /// In fr, this message translates to:
  /// **'Accueil'**
  String get navHome;

  /// No description provided for @navSearch.
  ///
  /// In fr, this message translates to:
  /// **'Recherche'**
  String get navSearch;

  /// No description provided for @navAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'Analyse'**
  String get navAnalysis;

  /// No description provided for @navAxone.
  ///
  /// In fr, this message translates to:
  /// **'Axone'**
  String get navAxone;

  /// No description provided for @navAbout.
  ///
  /// In fr, this message translates to:
  /// **'À propos'**
  String get navAbout;

  /// No description provided for @comingSoon.
  ///
  /// In fr, this message translates to:
  /// **'Bientôt disponible'**
  String get comingSoon;

  /// No description provided for @serverTitle.
  ///
  /// In fr, this message translates to:
  /// **'Serveur d\'analyse'**
  String get serverTitle;

  /// No description provided for @serverNotConfigured.
  ///
  /// In fr, this message translates to:
  /// **'Non configuré : l\'analyse des interactions est indisponible.'**
  String get serverNotConfigured;

  /// No description provided for @serverKeySaved.
  ///
  /// In fr, this message translates to:
  /// **'Clé enregistrée sur ce téléphone'**
  String get serverKeySaved;

  /// No description provided for @serverAddress.
  ///
  /// In fr, this message translates to:
  /// **'Adresse du serveur'**
  String get serverAddress;

  /// No description provided for @serverAddressHelp.
  ///
  /// In fr, this message translates to:
  /// **'https://domaine/chemin, ou http://192.168.… sur le réseau local'**
  String get serverAddressHelp;

  /// No description provided for @serverAddressInvalid.
  ///
  /// In fr, this message translates to:
  /// **'Adresse invalide (ex. https://mahaya.ddns.me/synapse)'**
  String get serverAddressInvalid;

  /// No description provided for @serverAddressHttpPublic.
  ///
  /// In fr, this message translates to:
  /// **'http:// seulement sur le réseau local (192.168.…, 10.…) ; sinon https://'**
  String get serverAddressHttpPublic;

  /// No description provided for @serverKey.
  ///
  /// In fr, this message translates to:
  /// **'Clé d\'accès'**
  String get serverKey;

  /// No description provided for @serverKeyHelp.
  ///
  /// In fr, this message translates to:
  /// **'Fournie par l\'administrateur du serveur'**
  String get serverKeyHelp;

  /// No description provided for @serverKeyReplace.
  ///
  /// In fr, this message translates to:
  /// **'Clé enregistrée : saisir pour la remplacer'**
  String get serverKeyReplace;

  /// No description provided for @serverSave.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer le serveur'**
  String get serverSave;

  /// No description provided for @serverSaved.
  ///
  /// In fr, this message translates to:
  /// **'Serveur enregistré'**
  String get serverSaved;

  /// No description provided for @serverDeleteKey.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer la clé'**
  String get serverDeleteKey;

  /// No description provided for @serverTest.
  ///
  /// In fr, this message translates to:
  /// **'Tester la connexion'**
  String get serverTest;

  /// No description provided for @serverTestOk.
  ///
  /// In fr, this message translates to:
  /// **'Connexion réussie. Nomenclature du serveur : {nomenclature} ; VIDAL {vidal} (livraison {livraison}).'**
  String serverTestOk(String nomenclature, String vidal, String livraison);

  /// No description provided for @apiNotConfigured.
  ///
  /// In fr, this message translates to:
  /// **'Renseignez l\'adresse et la clé du serveur.'**
  String get apiNotConfigured;

  /// No description provided for @apiUnreachable.
  ///
  /// In fr, this message translates to:
  /// **'Serveur injoignable. Vérifiez le Wi-Fi et l\'adresse.'**
  String get apiUnreachable;

  /// No description provided for @apiTimeout.
  ///
  /// In fr, this message translates to:
  /// **'Le serveur ne répond pas (délai dépassé).'**
  String get apiTimeout;

  /// No description provided for @apiUnauthorized.
  ///
  /// In fr, this message translates to:
  /// **'Clé d\'accès refusée par le serveur.'**
  String get apiUnauthorized;

  /// No description provided for @apiServer.
  ///
  /// In fr, this message translates to:
  /// **'Erreur du serveur. Réessayez plus tard.'**
  String get apiServer;

  /// No description provided for @apiInvalidResponse.
  ///
  /// In fr, this message translates to:
  /// **'Réponse inattendue du serveur.'**
  String get apiInvalidResponse;

  /// No description provided for @tabOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Ordonnance'**
  String get tabOrdonnance;

  /// No description provided for @tabInteractions.
  ///
  /// In fr, this message translates to:
  /// **'Interactions'**
  String get tabInteractions;

  /// No description provided for @tabEffets.
  ///
  /// In fr, this message translates to:
  /// **'Effets indésirables'**
  String get tabEffets;

  /// No description provided for @medicamentsCount.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{1 médicament} other{{n} médicaments}}'**
  String medicamentsCount(int n);

  /// No description provided for @alertesCount.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =0{aucune alerte} =1{1 alerte} other{{n} alertes}}'**
  String alertesCount(int n);

  /// No description provided for @ordonnanceEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Aucun médicament'**
  String get ordonnanceEmpty;

  /// No description provided for @ordonnanceEmptyText.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez au moins deux médicaments de l\'ordonnance pour vérifier leurs interactions.'**
  String get ordonnanceEmptyText;

  /// No description provided for @addMedicine.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter un médicament'**
  String get addMedicine;

  /// No description provided for @addMedicineHint.
  ///
  /// In fr, this message translates to:
  /// **'Marque, DCI ou labo'**
  String get addMedicineHint;

  /// No description provided for @photoSoon.
  ///
  /// In fr, this message translates to:
  /// **'Lire une ordonnance imprimée'**
  String get photoSoon;

  /// No description provided for @photoSoonNote.
  ///
  /// In fr, this message translates to:
  /// **'Bientôt : photographiez l\'ordonnance, les médicaments sont reconnus pour vous, à vérifier avant l\'analyse.'**
  String get photoSoonNote;

  /// No description provided for @ordonnanceList.
  ///
  /// In fr, this message translates to:
  /// **'Médicaments de l\'ordonnance'**
  String get ordonnanceList;

  /// No description provided for @swipeToRemove.
  ///
  /// In fr, this message translates to:
  /// **'Glisser pour retirer'**
  String get swipeToRemove;

  /// No description provided for @addSecond.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez un deuxième médicament pour vérifier les interactions.'**
  String get addSecond;

  /// No description provided for @seeInteractions.
  ///
  /// In fr, this message translates to:
  /// **'Voir les interactions'**
  String get seeInteractions;

  /// No description provided for @removeFromAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'Retirer de l\'analyse'**
  String get removeFromAnalysis;

  /// No description provided for @removeShort.
  ///
  /// In fr, this message translates to:
  /// **'Retirer'**
  String get removeShort;

  /// No description provided for @removedFromAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'{marque} retiré de l\'analyse'**
  String removedFromAnalysis(String marque);

  /// No description provided for @undo.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get undo;

  /// No description provided for @clearOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Vider l\'ordonnance'**
  String get clearOrdonnance;

  /// No description provided for @clearOrdonnanceTitle.
  ///
  /// In fr, this message translates to:
  /// **'Vider l\'ordonnance ?'**
  String get clearOrdonnanceTitle;

  /// No description provided for @clearOrdonnanceBody.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{Le médicament sera retiré.} other{Les {n} médicaments seront retirés.}}'**
  String clearOrdonnanceBody(int n);

  /// No description provided for @keep.
  ///
  /// In fr, this message translates to:
  /// **'Garder'**
  String get keep;

  /// No description provided for @clear.
  ///
  /// In fr, this message translates to:
  /// **'Vider'**
  String get clear;

  /// No description provided for @nonVerifAucune.
  ///
  /// In fr, this message translates to:
  /// **'Interactions non vérifiables · absent de VIDAL'**
  String get nonVerifAucune;

  /// No description provided for @nonVerifPartielle.
  ///
  /// In fr, this message translates to:
  /// **'Vérifié en partie · absent de VIDAL : {manquants}'**
  String nonVerifPartielle(String manquants);

  /// No description provided for @nonVerifLiaison.
  ///
  /// In fr, this message translates to:
  /// **'Interactions non vérifiées · correspondance à vérifier'**
  String get nonVerifLiaison;

  /// No description provided for @nonVerifAutre.
  ///
  /// In fr, this message translates to:
  /// **'Interactions non vérifiables · {raison}'**
  String nonVerifAutre(String raison);

  /// No description provided for @inconnuServeur.
  ///
  /// In fr, this message translates to:
  /// **'Non vérifié · inconnu du serveur'**
  String get inconnuServeur;

  /// No description provided for @analysisRunning.
  ///
  /// In fr, this message translates to:
  /// **'Analyse en cours…'**
  String get analysisRunning;

  /// No description provided for @effetsSoon.
  ///
  /// In fr, this message translates to:
  /// **'Les effets indésirables des médicaments seront affichés dans une prochaine version.'**
  String get effetsSoon;

  /// No description provided for @addProduct.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque}'**
  String addProduct(String marque);

  /// No description provided for @addProductRetired.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque} (retiré)'**
  String addProductRetired(String marque);

  /// No description provided for @added.
  ///
  /// In fr, this message translates to:
  /// **'Ajouté'**
  String get added;

  /// No description provided for @addedSnack.
  ///
  /// In fr, this message translates to:
  /// **'{marque} ajouté'**
  String addedSnack(String marque);

  /// No description provided for @seeAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'Voir l\'analyse'**
  String get seeAnalysis;

  /// No description provided for @close.
  ///
  /// In fr, this message translates to:
  /// **'Fermer'**
  String get close;

  /// No description provided for @done.
  ///
  /// In fr, this message translates to:
  /// **'Terminé'**
  String get done;

  /// No description provided for @doneCount.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{Terminé · 1 médicament} other{Terminé · {n} médicaments}}'**
  String doneCount(int n);

  /// No description provided for @alreadyInAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'{marque} est déjà dans l\'analyse'**
  String alreadyInAnalysis(String marque);

  /// No description provided for @ordonnanceFull.
  ///
  /// In fr, this message translates to:
  /// **'Analyse limitée à 30 médicaments au plus.'**
  String get ordonnanceFull;

  /// No description provided for @retiredSheetTitle.
  ///
  /// In fr, this message translates to:
  /// **'{marque} est retiré'**
  String retiredSheetTitle(String marque);

  /// No description provided for @addInstead.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque} à la place'**
  String addInstead(String marque);

  /// No description provided for @addShort.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter'**
  String get addShort;

  /// No description provided for @addAnyway.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque} quand même'**
  String addAnyway(String marque);

  /// No description provided for @addToAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque} à l\'analyse'**
  String addToAnalysis(String marque);

  /// No description provided for @addRetiredToAnalysis.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {marque} (retiré) à l\'analyse'**
  String addRetiredToAnalysis(String marque);

  /// No description provided for @codeDciLabel.
  ///
  /// In fr, this message translates to:
  /// **'code DCI {code}'**
  String codeDciLabel(String code);

  /// No description provided for @niveauCi.
  ///
  /// In fr, this message translates to:
  /// **'Contre-indication'**
  String get niveauCi;

  /// No description provided for @niveauAd.
  ///
  /// In fr, this message translates to:
  /// **'Association déconseillée'**
  String get niveauAd;

  /// No description provided for @niveauPe.
  ///
  /// In fr, this message translates to:
  /// **'Précaution d\'emploi'**
  String get niveauPe;

  /// No description provided for @niveauApc.
  ///
  /// In fr, this message translates to:
  /// **'À prendre en compte'**
  String get niveauApc;

  /// No description provided for @niveauIncertain.
  ///
  /// In fr, this message translates to:
  /// **'Incertain'**
  String get niveauIncertain;

  /// No description provided for @niveauAdCourt.
  ///
  /// In fr, this message translates to:
  /// **'Déconseillée'**
  String get niveauAdCourt;

  /// No description provided for @groupeCi.
  ///
  /// In fr, this message translates to:
  /// **'Contre-indications ({n})'**
  String groupeCi(int n);

  /// No description provided for @groupeAd.
  ///
  /// In fr, this message translates to:
  /// **'Associations déconseillées ({n})'**
  String groupeAd(int n);

  /// No description provided for @groupePe.
  ///
  /// In fr, this message translates to:
  /// **'Précautions d\'emploi ({n})'**
  String groupePe(int n);

  /// No description provided for @groupeApc.
  ///
  /// In fr, this message translates to:
  /// **'À prendre en compte ({n})'**
  String groupeApc(int n);

  /// No description provided for @groupeIncertain.
  ///
  /// In fr, this message translates to:
  /// **'Incertain ({n})'**
  String groupeIncertain(int n);

  /// No description provided for @filtrerGravite.
  ///
  /// In fr, this message translates to:
  /// **'Filtrer par gravité'**
  String get filtrerGravite;

  /// No description provided for @filtreAide.
  ///
  /// In fr, this message translates to:
  /// **'Touchez un niveau pour n\'afficher que celui-ci (niveaux à 0 grisés).'**
  String get filtreAide;

  /// No description provided for @niveauCompte.
  ///
  /// In fr, this message translates to:
  /// **'{niveau} : {n}'**
  String niveauCompte(String niveau, int n);

  /// No description provided for @ciBandeau.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{1 contre-indication} other{{n} contre-indications}}'**
  String ciBandeau(int n);

  /// No description provided for @ciATraiter.
  ///
  /// In fr, this message translates to:
  /// **'{couple} — à traiter avant la délivrance'**
  String ciATraiter(String couple);

  /// No description provided for @ciAutres.
  ///
  /// In fr, this message translates to:
  /// **'{couple} et {n, plural, =1{1 autre} other{{n} autres}} — à traiter avant la délivrance'**
  String ciAutres(String couple, int n);

  /// No description provided for @couple.
  ///
  /// In fr, this message translates to:
  /// **'{a} × {b}'**
  String couple(String a, String b);

  /// No description provided for @voirDetail.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{Voir le détail de 1 alerte} other{Voir le détail des {n} alertes}}'**
  String voirDetail(int n);

  /// No description provided for @diagrammeLegende.
  ///
  /// In fr, this message translates to:
  /// **'Couleur = niveau le plus grave du couple · touchez le diagramme pour le détail'**
  String get diagrammeLegende;

  /// No description provided for @diagrammeVide.
  ///
  /// In fr, this message translates to:
  /// **'Aucune alerte de ce niveau.'**
  String get diagrammeVide;

  /// No description provided for @diagrammeSemantique.
  ///
  /// In fr, this message translates to:
  /// **'Diagramme : {description}'**
  String diagrammeSemantique(String description);

  /// No description provided for @diagrammePaire.
  ///
  /// In fr, this message translates to:
  /// **'{a} et {b} : {niveaux}'**
  String diagrammePaire(String a, String b, String niveaux);

  /// No description provided for @nonVerifiableCourt.
  ///
  /// In fr, this message translates to:
  /// **'non vérifiable'**
  String get nonVerifiableCourt;

  /// No description provided for @listeAuLieuDiagramme.
  ///
  /// In fr, this message translates to:
  /// **'{n} médicaments : liste à la place du diagramme (au-delà de 8, le cercle devient illisible).'**
  String listeAuLieuDiagramme(int n);

  /// No description provided for @aucuneInteraction.
  ///
  /// In fr, this message translates to:
  /// **'Aucune interaction trouvée'**
  String get aucuneInteraction;

  /// No description provided for @aucuneInteractionTexte.
  ///
  /// In fr, this message translates to:
  /// **'Aucune interaction n\'a été trouvée entre les médicaments de l\'ordonnance.'**
  String get aucuneInteractionTexte;

  /// No description provided for @aucuneInteractionVerifies.
  ///
  /// In fr, this message translates to:
  /// **'Aucune interaction trouvée entre les médicaments vérifiés'**
  String get aucuneInteractionVerifies;

  /// No description provided for @absenceAlerte.
  ///
  /// In fr, this message translates to:
  /// **'L\'absence d\'alerte ne veut pas dire absence d\'interaction.'**
  String get absenceAlerte;

  /// No description provided for @noteAucune.
  ///
  /// In fr, this message translates to:
  /// **'interactions non vérifiables (absent de VIDAL).'**
  String get noteAucune;

  /// No description provided for @notePartielle.
  ///
  /// In fr, this message translates to:
  /// **'vérifié en partie ({manquants} absent de VIDAL).'**
  String notePartielle(String manquants);

  /// No description provided for @noteLiaison.
  ///
  /// In fr, this message translates to:
  /// **'interactions non vérifiées (correspondance à vérifier).'**
  String get noteLiaison;

  /// No description provided for @noteAutre.
  ///
  /// In fr, this message translates to:
  /// **'interactions non vérifiables ({raison}).'**
  String noteAutre(String raison);

  /// No description provided for @noteInconnu.
  ///
  /// In fr, this message translates to:
  /// **'non vérifié (inconnu du serveur).'**
  String get noteInconnu;

  /// No description provided for @interactionsVideTitre.
  ///
  /// In fr, this message translates to:
  /// **'Pas encore d\'interactions à vérifier'**
  String get interactionsVideTitre;

  /// No description provided for @interactionsVideTexte.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez au moins deux médicaments à l\'ordonnance pour vérifier leurs interactions.'**
  String get interactionsVideTexte;

  /// No description provided for @photoBientot.
  ///
  /// In fr, this message translates to:
  /// **'Photo d\'ordonnance imprimée'**
  String get photoBientot;

  /// No description provided for @alertesTitre.
  ///
  /// In fr, this message translates to:
  /// **'{n, plural, =1{1 alerte} other{{n} alertes}}'**
  String alertesTitre(int n);

  /// No description provided for @niveauxAffiches.
  ///
  /// In fr, this message translates to:
  /// **'Niveaux affichés :'**
  String get niveauxAffiches;

  /// No description provided for @tousModifier.
  ///
  /// In fr, this message translates to:
  /// **'Tous · modifier'**
  String get tousModifier;

  /// No description provided for @niveauModifier.
  ///
  /// In fr, this message translates to:
  /// **'{niveau} · modifier'**
  String niveauModifier(String niveau);

  /// No description provided for @risque.
  ///
  /// In fr, this message translates to:
  /// **'Risque'**
  String get risque;

  /// No description provided for @conduite.
  ///
  /// In fr, this message translates to:
  /// **'Conduite à tenir'**
  String get conduite;

  /// No description provided for @lireSuite.
  ///
  /// In fr, this message translates to:
  /// **'Lire la suite'**
  String get lireSuite;

  /// No description provided for @reduire.
  ///
  /// In fr, this message translates to:
  /// **'Réduire'**
  String get reduire;

  /// No description provided for @prisEnCompte.
  ///
  /// In fr, this message translates to:
  /// **'J\'ai pris en compte'**
  String get prisEnCompte;

  /// No description provided for @liaisonAVerifier.
  ///
  /// In fr, this message translates to:
  /// **'Correspondance du produit à vérifier'**
  String get liaisonAVerifier;

  /// No description provided for @nonVerifies.
  ///
  /// In fr, this message translates to:
  /// **'Non vérifiés ({n})'**
  String nonVerifies(int n);

  /// No description provided for @ficheDe.
  ///
  /// In fr, this message translates to:
  /// **'Fiche de {marque}'**
  String ficheDe(String marque);

  /// No description provided for @analyseIndisponible.
  ///
  /// In fr, this message translates to:
  /// **'L\'analyse a changé : revenez à la synthèse.'**
  String get analyseIndisponible;

  /// No description provided for @verifieEnPartieCourt.
  ///
  /// In fr, this message translates to:
  /// **'vérifié en partie'**
  String get verifieEnPartieCourt;

  /// No description provided for @ficheComplete.
  ///
  /// In fr, this message translates to:
  /// **'Fiche complète'**
  String get ficheComplete;

  /// No description provided for @dansCetteOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Dans cette ordonnance'**
  String get dansCetteOrdonnance;

  /// No description provided for @effetsBientot.
  ///
  /// In fr, this message translates to:
  /// **'Effets indésirables VIDAL par appareil : onglet « Effets indésirables » de l\'analyse, en choisissant ce médicament.'**
  String get effetsBientot;

  /// No description provided for @pasDansOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Ce médicament n\'est plus dans l\'ordonnance.'**
  String get pasDansOrdonnance;

  /// No description provided for @aucuneAvecAutres.
  ///
  /// In fr, this message translates to:
  /// **'Aucune interaction avec les autres médicaments de l\'ordonnance.'**
  String get aucuneAvecAutres;

  /// No description provided for @aucuneAvecVerifies.
  ///
  /// In fr, this message translates to:
  /// **'Aucune interaction trouvée avec les médicaments vérifiés.'**
  String get aucuneAvecVerifies;

  /// No description provided for @niveauAvec.
  ///
  /// In fr, this message translates to:
  /// **'{niveau} avec {autre}'**
  String niveauAvec(String niveau, String autre);

  /// No description provided for @homeSearch.
  ///
  /// In fr, this message translates to:
  /// **'Marque, DCI ou laboratoire'**
  String get homeSearch;

  /// No description provided for @essentiels.
  ///
  /// In fr, this message translates to:
  /// **'Les essentiels'**
  String get essentiels;

  /// No description provided for @tuileAnalyse.
  ///
  /// In fr, this message translates to:
  /// **'Analyser une ordonnance'**
  String get tuileAnalyse;

  /// No description provided for @tuileAnalyseSous.
  ///
  /// In fr, this message translates to:
  /// **'Interactions entre médicaments'**
  String get tuileAnalyseSous;

  /// No description provided for @tuileEquivalents.
  ///
  /// In fr, this message translates to:
  /// **'Équivalents marque / DCI'**
  String get tuileEquivalents;

  /// No description provided for @tuileEquivalentsSous.
  ///
  /// In fr, this message translates to:
  /// **'Même code DCI, même dosage'**
  String get tuileEquivalentsSous;

  /// No description provided for @tuilePhoto.
  ///
  /// In fr, this message translates to:
  /// **'Photo d\'ordonnance'**
  String get tuilePhoto;

  /// No description provided for @tuilePhotoSous.
  ///
  /// In fr, this message translates to:
  /// **'Imprimée, lue sur le téléphone'**
  String get tuilePhotoSous;

  /// No description provided for @tuileRetraits.
  ///
  /// In fr, this message translates to:
  /// **'Retirés et non renouvelés'**
  String get tuileRetraits;

  /// No description provided for @tuileRetraitsSous.
  ///
  /// In fr, this message translates to:
  /// **'Avec leurs équivalents'**
  String get tuileRetraitsSous;

  /// No description provided for @donneesAJour.
  ///
  /// In fr, this message translates to:
  /// **'Données à jour'**
  String get donneesAJour;

  /// No description provided for @donneesInstallees.
  ///
  /// In fr, this message translates to:
  /// **'Données installées'**
  String get donneesInstallees;

  /// No description provided for @donneesDetail.
  ///
  /// In fr, this message translates to:
  /// **'Nomenclature {version} · {produits} produits'**
  String donneesDetail(String version, String produits);

  /// No description provided for @segmentRetires.
  ///
  /// In fr, this message translates to:
  /// **'Retirés · {n}'**
  String segmentRetires(String n);

  /// No description provided for @segmentNonRenouveles.
  ///
  /// In fr, this message translates to:
  /// **'Non renouvelés · {n}'**
  String segmentNonRenouveles(String n);

  /// No description provided for @retraitsAide.
  ///
  /// In fr, this message translates to:
  /// **'Touchez un produit pour voir ses équivalents en vigueur.'**
  String get retraitsAide;

  /// No description provided for @axoneOpenFiche.
  ///
  /// In fr, this message translates to:
  /// **'Voir dans la fiche'**
  String get axoneOpenFiche;

  /// Libellé lu par le lecteur d'écran pour un renvoi [n] de la réponse.
  ///
  /// In fr, this message translates to:
  /// **'Référence {n} : {marques}, {rubrique}. Ouvrir la fiche VIDAL.'**
  String axoneSourceLink(int n, String marques, String rubrique);

  /// No description provided for @ficheVidalTitle.
  ///
  /// In fr, this message translates to:
  /// **'Fiche VIDAL · {marques}'**
  String ficheVidalTitle(String marques);

  /// No description provided for @ficheVidalCited.
  ///
  /// In fr, this message translates to:
  /// **'Passage cité'**
  String get ficheVidalCited;

  /// No description provided for @axoneNoFiche.
  ///
  /// In fr, this message translates to:
  /// **'Pas de fiche VIDAL pour : {marques}'**
  String axoneNoFiche(String marques);

  /// No description provided for @niveauRisque.
  ///
  /// In fr, this message translates to:
  /// **'Niveau {niveau}'**
  String niveauRisque(String niveau);

  /// No description provided for @axoneTitle.
  ///
  /// In fr, this message translates to:
  /// **'Axone'**
  String get axoneTitle;

  /// No description provided for @axoneAsk.
  ///
  /// In fr, this message translates to:
  /// **'Demander à Axone'**
  String get axoneAsk;

  /// No description provided for @axoneAskSub.
  ///
  /// In fr, this message translates to:
  /// **'L\'assistant qui répond à partir des fiches VIDAL de ces médicaments'**
  String get axoneAskSub;

  /// No description provided for @axoneNew.
  ///
  /// In fr, this message translates to:
  /// **'Nouvelle conversation'**
  String get axoneNew;

  /// No description provided for @axoneScopeNone.
  ///
  /// In fr, this message translates to:
  /// **'Pas d\'ordonnance en cours : nommez le médicament dans votre question.'**
  String get axoneScopeNone;

  /// No description provided for @axoneScopeOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Ordonnance en cours : {marques}'**
  String axoneScopeOrdonnance(String marques);

  /// No description provided for @axoneHello.
  ///
  /// In fr, this message translates to:
  /// **'Bonjour, je suis Axone'**
  String get axoneHello;

  /// No description provided for @axoneIntro.
  ///
  /// In fr, this message translates to:
  /// **'Je réponds à vos questions à partir des fiches VIDAL des médicaments de l\'ordonnance en cours ou de ceux que vous nommez. Chaque information renvoie au passage cité de la fiche.'**
  String get axoneIntro;

  /// No description provided for @axoneSuggestions.
  ///
  /// In fr, this message translates to:
  /// **'Pour commencer'**
  String get axoneSuggestions;

  /// No description provided for @axoneSuggestGrossesse.
  ///
  /// In fr, this message translates to:
  /// **'Grossesse et allaitement ?'**
  String get axoneSuggestGrossesse;

  /// No description provided for @axoneSuggestPosologie.
  ///
  /// In fr, this message translates to:
  /// **'Posologie chez l\'adulte ?'**
  String get axoneSuggestPosologie;

  /// No description provided for @axoneSuggestEffets.
  ///
  /// In fr, this message translates to:
  /// **'Effets indésirables fréquents ?'**
  String get axoneSuggestEffets;

  /// No description provided for @axoneSuggestRein.
  ///
  /// In fr, this message translates to:
  /// **'Insuffisance rénale ?'**
  String get axoneSuggestRein;

  /// No description provided for @axoneYou.
  ///
  /// In fr, this message translates to:
  /// **'Vous'**
  String get axoneYou;

  /// No description provided for @axoneExtractsOnly.
  ///
  /// In fr, this message translates to:
  /// **'Je n\'ai pas pu rédiger de réponse vérifiée à partir des fiches. Ces rubriques VIDAL traitent du sujet :'**
  String get axoneExtractsOnly;

  /// No description provided for @axoneNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Je ne trouve pas cette information dans les fiches VIDAL.'**
  String get axoneNotFound;

  /// No description provided for @axoneCheck.
  ///
  /// In fr, this message translates to:
  /// **'Touchez un numéro pour lire le passage dans la fiche VIDAL.'**
  String get axoneCheck;

  /// No description provided for @axoneThinking.
  ///
  /// In fr, this message translates to:
  /// **'Axone consulte les fiches VIDAL…'**
  String get axoneThinking;

  /// No description provided for @axoneHint.
  ///
  /// In fr, this message translates to:
  /// **'Votre question à Axone'**
  String get axoneHint;

  /// No description provided for @axoneSend.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer'**
  String get axoneSend;

  /// No description provided for @axonePrivacy.
  ///
  /// In fr, this message translates to:
  /// **'Sans nom ni donnée du patient · réponses tirées de VIDAL : la décision reste au pharmacien.'**
  String get axonePrivacy;

  /// No description provided for @effetsVideTitre.
  ///
  /// In fr, this message translates to:
  /// **'Pas encore d\'effets indésirables à afficher'**
  String get effetsVideTitre;

  /// No description provided for @effetsVideTexte.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez un médicament à l\'ordonnance pour voir ses effets indésirables, rangés par appareil.'**
  String get effetsVideTexte;

  /// No description provided for @effetsChargement.
  ///
  /// In fr, this message translates to:
  /// **'Recherche des effets indésirables…'**
  String get effetsChargement;

  /// No description provided for @effetsPortee.
  ///
  /// In fr, this message translates to:
  /// **'Médicaments'**
  String get effetsPortee;

  /// No description provided for @effetsTouteOrdonnance.
  ///
  /// In fr, this message translates to:
  /// **'Toute l\'ordonnance'**
  String get effetsTouteOrdonnance;

  /// No description provided for @effetsFiltreFrequence.
  ///
  /// In fr, this message translates to:
  /// **'Filtrer par fréquence'**
  String get effetsFiltreFrequence;

  /// No description provided for @effetsNonPrecisee.
  ///
  /// In fr, this message translates to:
  /// **'Non précisée'**
  String get effetsNonPrecisee;

  /// No description provided for @effetsParAppareil.
  ///
  /// In fr, this message translates to:
  /// **'Par appareil'**
  String get effetsParAppareil;

  /// No description provided for @effetsTri.
  ///
  /// In fr, this message translates to:
  /// **'Trier les appareils'**
  String get effetsTri;

  /// No description provided for @effetsTriNombre.
  ///
  /// In fr, this message translates to:
  /// **'Nombre'**
  String get effetsTriNombre;

  /// No description provided for @effetsTriNom.
  ///
  /// In fr, this message translates to:
  /// **'A–Z'**
  String get effetsTriNom;

  /// No description provided for @effetsCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 effet} other{{count} effets}}'**
  String effetsCount(int count);

  /// No description provided for @effetsTotal.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{Aucun effet} =1{1 effet indésirable} other{{count} effets indésirables}}'**
  String effetsTotal(int count);

  /// No description provided for @effetsCommuns.
  ///
  /// In fr, this message translates to:
  /// **'Effets communs à plusieurs médicaments'**
  String get effetsCommuns;

  /// No description provided for @effetsCommunsTous.
  ///
  /// In fr, this message translates to:
  /// **'Afficher les {count}'**
  String effetsCommunsTous(int count);

  /// No description provided for @effetsAucunFiltre.
  ///
  /// In fr, this message translates to:
  /// **'Aucun effet indésirable à cette fréquence.'**
  String get effetsAucunFiltre;

  /// No description provided for @effetsEffacerFiltre.
  ///
  /// In fr, this message translates to:
  /// **'Effacer le filtre'**
  String get effetsEffacerFiltre;

  /// No description provided for @effetsSansDonnees.
  ///
  /// In fr, this message translates to:
  /// **'{marque} : effets indésirables absents de VIDAL — consulter la notice.'**
  String effetsSansDonnees(String marque);

  /// No description provided for @effetsLiaison.
  ///
  /// In fr, this message translates to:
  /// **'{marque} : correspondance VIDAL à vérifier.'**
  String effetsLiaison(String marque);

  /// No description provided for @effetsInconnus.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 médicament inconnu du serveur : ses effets ne sont pas affichés.} other{{count} médicaments inconnus du serveur : leurs effets ne sont pas affichés.}}'**
  String effetsInconnus(int count);

  /// No description provided for @effetsSourceRcp.
  ///
  /// In fr, this message translates to:
  /// **'fréquences issues des RCP'**
  String get effetsSourceRcp;

  /// No description provided for @effetsAppareilTitre.
  ///
  /// In fr, this message translates to:
  /// **'{appareil} · {count}'**
  String effetsAppareilTitre(String appareil, int count);

  /// No description provided for @effetsCitation.
  ///
  /// In fr, this message translates to:
  /// **'{marque} : {frequence}'**
  String effetsCitation(String marque, String frequence);

  /// No description provided for @axoneReferences.
  ///
  /// In fr, this message translates to:
  /// **'Références'**
  String get axoneReferences;

  /// No description provided for @axoneRetirees.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 phrase non vérifiable contre les fiches a été retirée.} other{{count} phrases non vérifiables contre les fiches ont été retirées.}}'**
  String axoneRetirees(int count);

  /// No description provided for @axoneSansRedaction.
  ///
  /// In fr, this message translates to:
  /// **'Rédaction indisponible sur le serveur : références seules.'**
  String get axoneSansRedaction;

  /// No description provided for @lectureSourceTitre.
  ///
  /// In fr, this message translates to:
  /// **'Lire une ordonnance imprimée'**
  String get lectureSourceTitre;

  /// No description provided for @lecturePhoto.
  ///
  /// In fr, this message translates to:
  /// **'Prendre une photo'**
  String get lecturePhoto;

  /// No description provided for @lectureGalerie.
  ///
  /// In fr, this message translates to:
  /// **'Choisir une image'**
  String get lectureGalerie;

  /// No description provided for @lectureConfidentialite.
  ///
  /// In fr, this message translates to:
  /// **'Lue sur le téléphone : l\'image ne quitte pas l\'appareil et n\'est pas conservée.'**
  String get lectureConfidentialite;

  /// No description provided for @lectureConseil.
  ///
  /// In fr, this message translates to:
  /// **'Ordonnance imprimée, à plat, bien éclairée, cadrée sur les médicaments.'**
  String get lectureConseil;

  /// No description provided for @lectureTitre.
  ///
  /// In fr, this message translates to:
  /// **'Ordonnance lue'**
  String get lectureTitre;

  /// No description provided for @lectureEnCours.
  ///
  /// In fr, this message translates to:
  /// **'Lecture de l\'ordonnance…'**
  String get lectureEnCours;

  /// No description provided for @lectureEchec.
  ///
  /// In fr, this message translates to:
  /// **'La lecture a échoué. Reprenez la photo, bien à plat et éclairée.'**
  String get lectureEchec;

  /// No description provided for @lectureAucune.
  ///
  /// In fr, this message translates to:
  /// **'Aucun médicament de la nomenclature n\'a été reconnu. Reprenez la photo ou ajoutez les médicaments par la recherche.'**
  String get lectureAucune;

  /// No description provided for @lectureReprendre.
  ///
  /// In fr, this message translates to:
  /// **'Reprendre une photo'**
  String get lectureReprendre;

  /// No description provided for @lectureVerifier.
  ///
  /// In fr, this message translates to:
  /// **'Comparez chaque ligne à l\'image avant de l\'ajouter.'**
  String get lectureVerifier;

  /// No description provided for @lectureIdentifiee.
  ///
  /// In fr, this message translates to:
  /// **'Identifié'**
  String get lectureIdentifiee;

  /// No description provided for @lectureAConfirmer.
  ///
  /// In fr, this message translates to:
  /// **'À confirmer'**
  String get lectureAConfirmer;

  /// No description provided for @lectureLu.
  ///
  /// In fr, this message translates to:
  /// **'Lu : {texte}'**
  String lectureLu(String texte);

  /// No description provided for @lecturePosologie.
  ///
  /// In fr, this message translates to:
  /// **'Posologie lue : {texte}'**
  String lecturePosologie(String texte);

  /// No description provided for @lectureDci.
  ///
  /// In fr, this message translates to:
  /// **'Écrit en DCI : choisissez le produit délivré.'**
  String get lectureDci;

  /// No description provided for @lectureDosageIncoherent.
  ///
  /// In fr, this message translates to:
  /// **'Le dosage lu n\'existe pas pour ce médicament.'**
  String get lectureDosageIncoherent;

  /// No description provided for @lectureFormeIncoherente.
  ///
  /// In fr, this message translates to:
  /// **'La forme lue n\'existe pas pour ce médicament.'**
  String get lectureFormeIncoherente;

  /// No description provided for @lectureChoisir.
  ///
  /// In fr, this message translates to:
  /// **'Choisir le produit'**
  String get lectureChoisir;

  /// No description provided for @lectureChanger.
  ///
  /// In fr, this message translates to:
  /// **'Changer'**
  String get lectureChanger;

  /// No description provided for @lectureRetenir.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {produit}'**
  String lectureRetenir(String produit);

  /// No description provided for @lectureChoixTitre.
  ///
  /// In fr, this message translates to:
  /// **'Choisir le produit délivré'**
  String get lectureChoixTitre;

  /// No description provided for @lectureGroupe.
  ///
  /// In fr, this message translates to:
  /// **'{nom} {dosage} · {forme} : équivalents'**
  String lectureGroupe(String nom, String dosage, String forme);

  /// No description provided for @lectureAjouter.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{Aucun médicament choisi} =1{Ajouter 1 médicament} other{Ajouter {count} médicaments}}'**
  String lectureAjouter(int count);

  /// No description provided for @lectureAjoutes.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{Aucun médicament ajouté} =1{1 médicament ajouté à l\'ordonnance} other{{count} médicaments ajoutés à l\'ordonnance}}'**
  String lectureAjoutes(int count);

  /// No description provided for @lectureDetail.
  ///
  /// In fr, this message translates to:
  /// **'Détail technique (à transmettre) :'**
  String get lectureDetail;

  /// No description provided for @tabConseils.
  ///
  /// In fr, this message translates to:
  /// **'Conseils'**
  String get tabConseils;

  /// No description provided for @conseilsVideTitre.
  ///
  /// In fr, this message translates to:
  /// **'Pas encore de conseils à afficher'**
  String get conseilsVideTitre;

  /// No description provided for @conseilsVideTexte.
  ///
  /// In fr, this message translates to:
  /// **'Ajoutez un médicament à l\'ordonnance pour voir les conseils à donner au patient.'**
  String get conseilsVideTexte;

  /// No description provided for @conseilsChargement.
  ///
  /// In fr, this message translates to:
  /// **'Recherche des conseils…'**
  String get conseilsChargement;

  /// No description provided for @conseilsAValider.
  ///
  /// In fr, this message translates to:
  /// **'Conseils générés à partir de VIDAL, à valider : vérifiez-les avant de les transmettre au patient.'**
  String get conseilsAValider;

  /// No description provided for @conseilsLangue.
  ///
  /// In fr, this message translates to:
  /// **'Langue des conseils'**
  String get conseilsLangue;

  /// No description provided for @conseilsFrancais.
  ///
  /// In fr, this message translates to:
  /// **'Français'**
  String get conseilsFrancais;

  /// No description provided for @conseilsArabe.
  ///
  /// In fr, this message translates to:
  /// **'العربية'**
  String get conseilsArabe;

  /// No description provided for @conseilsAucun.
  ///
  /// In fr, this message translates to:
  /// **'Pas de conseil VIDAL pour ce médicament.'**
  String get conseilsAucun;

  /// No description provided for @conseilsInconnus.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 médicament inconnu du serveur : sans conseil.} other{{count} médicaments inconnus du serveur : sans conseil.}}'**
  String conseilsInconnus(int count);

  /// No description provided for @conseilsSource.
  ///
  /// In fr, this message translates to:
  /// **'Source {n} : {rubrique}. Ouvrir la fiche VIDAL.'**
  String conseilsSource(int n, String rubrique);

  /// No description provided for @themePrise.
  ///
  /// In fr, this message translates to:
  /// **'Prise'**
  String get themePrise;

  /// No description provided for @themeInformation.
  ///
  /// In fr, this message translates to:
  /// **'Information'**
  String get themeInformation;

  /// No description provided for @themeMesures.
  ///
  /// In fr, this message translates to:
  /// **'Mesures'**
  String get themeMesures;

  /// No description provided for @themeAlimentation.
  ///
  /// In fr, this message translates to:
  /// **'Alimentation'**
  String get themeAlimentation;

  /// No description provided for @themeConduite.
  ///
  /// In fr, this message translates to:
  /// **'Conduite'**
  String get themeConduite;

  /// No description provided for @themeSoleil.
  ///
  /// In fr, this message translates to:
  /// **'Soleil'**
  String get themeSoleil;

  /// No description provided for @themeAlerte.
  ///
  /// In fr, this message translates to:
  /// **'Signes d\'alerte'**
  String get themeAlerte;

  /// No description provided for @themeSurveillance.
  ///
  /// In fr, this message translates to:
  /// **'Surveillance'**
  String get themeSurveillance;

  /// No description provided for @themeGrossesse.
  ///
  /// In fr, this message translates to:
  /// **'Grossesse'**
  String get themeGrossesse;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
