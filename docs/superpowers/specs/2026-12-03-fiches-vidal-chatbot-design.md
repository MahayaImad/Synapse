# Conception — Fiches VIDAL par groupe DCI et questions du pharmacien (RAG)

Statut : **étape 1 faite** (import des fiches, `GET /v1/produits/{id}/vidal`). Décisions de l'utilisateur (2026-12-03) : réponses en **extraits cités**,
LLM = **API Claude**, fiches HTML **sur le serveur**.

## But

Donner au pharmacien, pour chaque médicament de l'ordonnance, le contenu de la fiche VIDAL de son groupe DCI
(`vmp_<id>.html`, une fiche par commonnamegroup : indications, posologie, contre-indications, précautions,
interactions, grossesse et allaitement, risques, surveillance, conseils, effets indésirables) et lui permettre de
poser une question en langage courant sur ces fiches.

## Règles (cahier des charges, CLAUDE.md)

1. **Le contenu VIDAL reste sur le serveur.** La licence actuelle est une licence de recherche : rien n'est
   embarqué dans l'app ni conservé sur le téléphone. L'app affiche ce que l'API renvoie, au moment de la demande.
2. **Aucune dose, contre-indication ni interaction produite par le LLM.** Ces contenus sont toujours le texte VIDAL
   exact, affiché tel quel avec sa rubrique et sa source. Le LLM choisit les passages pertinents et peut écrire une
   phrase de liaison ; il ne recopie ni ne reformule un chiffre, une unité, une posologie ou un niveau de gravité.
3. **« Incertain » plutôt qu'une réponse douteuse** : aucun passage pertinent → « Je ne trouve pas cette information
   dans les fiches VIDAL des médicaments de l'ordonnance ».
4. **Citation obligatoire** (licence VIDAL, précisée le 2026-12-03 : contenu mot à mot ou résumé autorisé **à
   condition de citer VIDAL**) : chaque extrait, chaque fiche et chaque synthèse affichent « © VIDAL — fiche VMP n,
   révision du … » et la livraison. Un contenu VIDAL sans citation est un défaut bloquant.
5. **Le pharmacien décide** ; avertissement permanent sous chaque réponse.

## API Claude

La licence autorise le résumé cité (réponse de l'utilisateur, 2026-12-03). Avec l'API Claude, la question et les
extraits VIDAL partent chez Anthropic (hors d'Algérie) : à garder par écrit avec la licence. Par défaut :

- le module LLM est livré **désactivé** (`SYNAPSE_LLM=off`) ; le mode « extraits seuls » (recherche sans LLM)
  fonctionne déjà ;
- la clé Anthropic n'est jamais dans git ni dans un chat : `ANTHROPIC_API_KEY` dans `~/.config/synapse/api.env`
  (chmod 600) sur le serveur.

Données patient : la question ne doit contenir **aucune donnée patient**. L'app l'indique sous le champ ; le serveur
n'envoie que la question et les extraits (jamais l'ordonnance complète ni d'identifiant de pharmacie) et ne
journalise pas les questions.

## Architecture

```
vmp_<id>.html (serveur) ──synapse-admin vidal fiches──▶ fiches-AAAA-MM.sqlite (rubriques + FTS5)
                                                              │
App ──HTTPS──▶ /synapse/v1/produits/{id}/fiche ───────────────┤  rubriques verbatim (sans LLM)
App ──HTTPS──▶ /synapse/v1/question {produits, question} ─────┘  recherche ▶ (Claude) ▶ extraits cités
```

### 1. Import des fiches (`synapse-admin vidal fiches`, règles déterministes)

- Lit chaque `vmp_<id>.html` (BeautifulSoup) et découpe par rubrique, d'après les identifiants stables du gabarit
  VIDAL : `ind`, `dos`, `con`, `prec`, `int`, `prla`, `Risqueslisautraitement`, `PatientsMonitoring`,
  `Mesuresassocierautraitement`, `Informationdesprofessionnelsdesantetdespatients`, `ade`, etc.
- Conserve pour chaque passage : VMP id, rubrique, niveau de risque affiché (X, III, II, I), texte exact, dates de
  modification et de révision de la fiche, livraison VIDAL.
- Rattache chaque produit à sa fiche : `vmp_<n>.html` = groupe `commonNameGroupId` n (vérifié : 5 614 groupes,
  5 615 fiches, table `commonnamegroup_document` 1 pour 1) ; les groupes de chaque produit sont déjà dans le fichier
  d'analyse (`produit.groupes`). Groupe sans fiche : listé dans `sans_fiche`.
- Écrit `fiches-vidal-LIVRAISON.sqlite` (lien stable `~/synapse-donnees/fiches.sqlite`, comme l'analyse) avec
  un index plein texte FTS5 (français, sans accents). Rapport : fiches lues, rubriques inconnues, produits sans fiche.

### 2. Fiche structurée (`GET /v1/produits/{id}/fiche`, sans LLM)

Rubriques verbatim pour un produit. Dans l'app : remplit l'onglet **Effets indésirables** et une section
**Précautions, grossesse, conseils** de la fiche E (aujourd'hui « bientôt »). Rien n'est mis en cache sur le téléphone.

### 3. Questions (`POST /v1/question`)

1. **Recherche** (déterministe) : FTS5 BM25 limitée aux fiches des produits de l'ordonnance (2 à 30 identifiants) ;
   meilleurs passages (au plus ~12, ~6 000 caractères).
2. **Sélection par Claude** (si `SYNAPSE_LLM=claude`) : le modèle reçoit la question et les passages numérotés, et
   renvoie un JSON validé par schéma : `{ "passages": [ids], "liaison": "phrase courte", "incertain": bool }`.
3. **Garde-fous du serveur** (déterministes) : ids inconnus ignorés ; `liaison` rejetée si elle contient un chiffre,
   une unité (mg, ml, g, UI…), un terme de gravité (contre-indiqué, déconseillé…) ou un nom de produit absent des
   passages → réponse en extraits seuls. Délai dépassé ou erreur API → extraits seuls.
4. **Réponse** : passages choisis, **texte VIDAL exact**, avec rubrique, produit, source et version, plus la phrase de
   liaison éventuelle, présentée comme telle (« Synthèse — à vérifier dans les extraits »).

Modèle : configurable (`SYNAPSE_LLM_MODELE`), par défaut le modèle Claude le plus capable du moment ; sorties
structurées ; aucun historique de conversation conservé sur le serveur.

### 4. App

- Fiche E et fiche produit : rubriques VIDAL (onglet Effets indésirables, section Précautions et conseils).
- Analyse : bouton « Poser une question » → écran de question (champ, rappel « pas de nom de patient »), réponse
  sous forme de cartes d'extraits avec source ; « incertain » explicite ; erreurs réseau comme pour l'analyse.
- Rien n'est enregistré sur le téléphone (ni question, ni réponse).

## Tests

- Import : fiches réelles anonymisées en fixtures ? **Non** (contenu VIDAL) : fixtures **synthétiques** au même
  gabarit HTML, versionnées ; fiches réelles seulement sur le serveur (`bench/`, ignoré par git).
- Garde-fous : jeux de « liaisons » piégées (doses, unités, gravités) toujours rejetés.
- Évaluation sur le serveur (hors git) : 50 questions réelles de pharmacien, vérification que 100 % des doses
  affichées sont du texte VIDAL exact (cible du cahier des charges : 0 dose inventée).

## Étapes

1. Fait : import (`synapse-admin vidal fiches`), passages indexés (FTS5, contexte = titres au-dessus), point d'accès
   `GET /v1/produits/{id}/vidal` (503 si `SYNAPSE_FICHES` absent).
2. Fait : recherche hybride (`POST /v1/question`, extraits seuls, aucun LLM) : plein texte BM25 + vecteurs BGE-M3
   locaux (Ollama, `synapse-admin vidal vecteurs`), limitée aux fiches des produits (comparaison directe, pas
   d'index approximatif), fusion par rang réciproque (RRF, k = 60), seuil cosinus 0.5 à calibrer. Repli plein texte si
   l'encodeur est absent. Un vecteur par couple (contexte, texte) distinct.
3. App : onglet Effets indésirables et section Précautions et conseils de la fiche E, avec citation.
4. Fait : écran de question dans l'app ; réponse rédigée par Claude derrière `SYNAPSE_LLM=claude` (module
   `vidal_claude`, sortie JSON par schéma, effort bas, repli serveur `fallbacks`, délai 20 s). Demande du
   pharmacien (2026-12-03) : une réponse claire avec référence cliquable, pas une simple indication de rubrique.
   La réponse (`reponse` : phrases `{texte, sources}`) reformule les extraits ; chaque phrase est vérifiée contre les
   passages qu'elle cite (nombres, gravités et conduites, négations, formules rassurantes, noms) — une phrase hors
   règle retire toute la réponse, les doses et niveaux restent donc ceux de VIDAL. Chaque renvoi ouvre la fiche
   complète (`GET /v1/fiches/{groupe}`) au passage cité, surligné. Les extraits exacts restent affichés.

## Hors périmètre

Traduction arabe des fiches, questions sans ordonnance, mémoire de conversation, lecture d'ordonnance par photo.
