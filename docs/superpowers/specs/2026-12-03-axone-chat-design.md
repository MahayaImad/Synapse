# Conception — Axone, assistant conversationnel limité aux fiches VIDAL

Demande du pharmacien (2026-12-03) : remplacer l'écran « Question sur l'ordonnance » par un vrai chat, nommé
**Axone**, dont les réponses restent limitées aux fiches VIDAL (RAG). Choix validés :

- **Périmètre** : produits de l'ordonnance en cours **et** médicaments nommés dans la conversation (marque ou DCI
  reconnue dans la nomenclature), toujours via leurs fiches VIDAL ;
- **Accès** : onglet dédié « Axone » dans la barre du bas, avec ou sans ordonnance ;
- **Historique** : en mémoire tant que l'app est ouverte, bouton « Nouvelle conversation » ; rien n'est enregistré,
  ni sur le téléphone ni sur le serveur.

## Règles conservées (CLAUDE.md, licence VIDAL)

- Claude reformule les passages VIDAL ; chaque phrase de contenu cite ses passages et est vérifiée contre eux
  (nombres, gravités et conduites, négations, formules rassurantes, noms) — une phrase hors règle retire la réponse.
- Phrases sans source permises seulement pour la conversation (salut, demande de précision, « je ne trouve pas ») :
  aucun nombre, aucun terme de gravité ou de conduite, aucun nom hors périmètre.
- Chaque renvoi ouvre la fiche VIDAL au passage cité ; « © VIDAL, livraison … » sous chaque réponse.
- Seuls la conversation (textes) et les passages partent chez Anthropic ; aucune donnée patient (rappel sous la
  saisie), aucun identifiant ; rien n'est journalisé.

## Serveur : `POST /v1/axone`

Entrée : `produits` (0 à 30 identifiants, l'ordonnance), `messages` (1 à 20 tours `{role: pharmacien|axone, texte}`,
dernier tour du pharmacien, 1 000 caractères par question, 4 000 par réponse).

1. **Médicaments** (déterministe) : marques et DCI de la nomenclature reconnues dans les messages du pharmacien.
   Focus = médicaments du dernier message qui en nomme ; aucun nommé → ordonnance ; « ordonnance » dans le dernier
   message → ordonnance ajoutée.
2. **Recherche** hybride existante sur les fiches du focus ; requête = deux dernières questions (suivi des relances
   « et pendant l'allaitement ? »).
3. **Claude** : historique (10 derniers tours) + passages numérotés du tour ; sortie JSON par schéma
   `{reponse: [{texte, sources}], incertain}` ; garde-fous ci-dessus.
4. **Repli** (pas de clé, panne, réponse retirée) : passages les plus proches, affichés comme extraits.

Sortie : `reponse`, `extraits` (texte VIDAL exact, cités), `medicaments` (`{nom, groupes, origine}` :
ordonnance | conversation), `sans_fiche`, `selection`, `mode`, `incertain`, `source`, `avertissement`.

## App : onglet Axone

Bulles (pharmacien / Axone), renvois numérotés cliquables vers la fiche, saisie en bas avec rappel « sans donnée
patient », indicateur de réflexion, erreur avec « Réessayer », bandeau du périmètre (ordonnance en cours), questions
de départ. L'écran Analyse ouvre l'onglet Axone. Conversation dans un `ChangeNotifier` en mémoire.
