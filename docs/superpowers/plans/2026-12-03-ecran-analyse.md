# Plan — Écran Analyse (interactions d'une ordonnance)

Maquettes validées : `docs/maquettes/` (1, 2, 3, 3b, 3c, 4, 4b, 5, A, B, C2, C3, D, D2, E).
API : `docs/superpowers/specs/2026-12-02-api-design.md` (`POST /v1/analyse`, clé `X-Cle-API`), serveur en mode
réseau local `http://192.168.100.33:8100`. Thème : plan `2026-12-03-theme-palette.md` (terminé).
Méthode : TDD (`flutter test`), captures relues, audit (grille Impeccable, RTL), APK de test à la fin.

## Décisions de conception

1. **Aucune donnée patient.** L'ordonnance en cours vit en mémoire seulement : jamais écrite sur le téléphone,
   effacée à la fermeture de l'app ou par « Nouvelle ordonnance ». Seuls des identifiants de produits partent
   vers le serveur. La case « J'ai pris en compte » (écran 5) est aussi en mémoire.
2. **Identifiants communs.** L'app envoie les identifiants (UUID stables) de sa nomenclature embarquée ; le
   serveur les résout dans sa publication. Si les versions diffèrent, les produits que le serveur ne connaît pas
   reviennent en `inconnus` et sont affichés comme non vérifiés, jamais ignorés. La version de la nomenclature
   du serveur est affichée à côté de celle de l'app quand elles diffèrent.
3. **Jamais de faux « aucune interaction ».** Le message « Aucune interaction trouvée » n'apparaît que si
   l'analyse a réussi, sans produit non vérifiable ni inconnu. Sinon : « Aucune interaction trouvée entre les
   produits vérifiés » suivi de la liste de ceux qui n'ont pas pu l'être (couverture partielle ou absente).
   Serveur injoignable, clé refusée, délai dépassé : message d'erreur et « Réessayer », jamais un écran vide.
4. **Gravités VIDAL.** 40 CI, 30 AD, 20 PE, 10 APC, couleurs et sigles du thème ; un code inconnu s'affiche en
   gris « incertain » avec le libellé reçu. Chaque alerte affiche la source et la version reçues du serveur ;
   `liaison_a_verifier` affiche « correspondance à vérifier ». Textes VIDAL affichés tels quels.
5. **Conseils patient (écran E) et effets indésirables (D, D2).** Les données ne sont pas encore servies par
   l'API (tables VIDAL non sondées) : la section « Conseils » est masquée et l'onglet Effets indésirables affiche
   « Bientôt disponible ». Aucun texte n'est inventé ni produit par un LLM.
6. **Réseau local.** Android bloque le HTTP en clair : autorisé uniquement pour l'adresse du serveur
   (`network_security_config.xml`, domaine `192.168.100.33`) ; tout autre hôte reste en HTTPS. Changer d'adresse
   locale demande une nouvelle construction (limite assumée tant qu'il n'y a pas d'HTTPS public).
7. **Clé d'accès.** Saisie dans À propos, stockée dans le Keystore Android (`flutter_secure_storage`), jamais
   affichée en clair après saisie, jamais dans les journaux.
8. **Diagramme (écran 4).** Cercle des produits et cordes colorées par gravité jusqu'à 8 produits ; au-delà,
   liste (écran 4b). Filtres par niveau partagés entre 4, 4b et 5.

## Étapes

1. **Réglages serveur** — adresse (http seulement pour une IP privée, sinon https) et clé (Keystore) dans
   À propos ; bouton « Tester la connexion » (`/v1/sante` puis `/v1/version`) ; configuration réseau Android.
   Tests : validation d'adresse, clé jamais réaffichée, messages d'erreur.
2. **Client API** — `AnalyseClient` (`http`, délai 10 s) : `version()`, `analyser(ids)` ; modèles `Alerte`,
   `NonVerifiable`, `ResultatAnalyse` ; erreurs typées (injoignable, clé refusée, délai, réponse invalide).
   Tests avec `MockClient`, réponses réelles de l'API comme fixtures.
3. **Ordonnance en mémoire** — `Ordonnance` (`ChangeNotifier`) : ajout (doublon refusé, 30 au plus), retrait
   avec annulation, vider ; analyse relancée à chaque changement (≥ 2 produits), résultats périmés ignorés.
4. **Onglet Analyse, ordonnance** — écrans 1 (vide, bouton photo « bientôt ») et 2 (liste, glisser pour
   retirer + « Annuler », carte → fiche E) ; onglets internes Ordonnance / Interactions / Effets indésirables
   avec compteurs.
5. **Ajout** — écran 3 (recherche existante avec bouton « + » et « Ajouté »), 3b (produit retiré : feuille
   d'équivalents, « Ajouter quand même »), 3c (retour avec message « ajouté · Voir l'analyse ») ; fiche produit
   C2 / C3 (bouton rond « + » ou coche).
6. **Interactions** — B (vide), 4 (synthèse : bandeau CI, compteurs-filtres, diagramme), 4b (liste au-delà de
   8), 5 (détail groupé par niveau, « Lire la suite », « J'ai pris en compte », source), non vérifiables et
   inconnus, états chargement / erreur.
7. **Fiche depuis l'analyse (E)** — « Dans cette ordonnance » (alertes du produit), « Retirer de l'analyse » ;
   onglet Effets indésirables « bientôt ».
8. **Accueil (A)** — tuiles vives (Analyser une ordonnance, Rechercher, …) ; l'app démarre sur l'Accueil.
9. **Vérification** — captures relues (clair, sombre, 200 %, RTL), audit, APK de test envoyé, essai réel sur le
   serveur en réseau local.

## Hors périmètre

Photo et lecture d'ordonnance, conseils patient et effets indésirables (données à sonder), HTTPS public,
traduction arabe, historique des analyses.
