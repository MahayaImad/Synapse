# Conception — Fiches VIDAL par groupe DCI et questions du pharmacien (RAG)

Statut : **proposition, à valider**. Décisions de l'utilisateur (2026-12-03) : réponses en **extraits cités**,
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
4. **Source et version** sur chaque extrait : « VIDAL, fiche VMP 153, rubrique Posologie, livraison … ».
5. **Le pharmacien décide** ; avertissement permanent sous chaque réponse.

## Prérequis bloquant pour l'API Claude

Le cahier des charges (§ Licences) exige que la licence autorise explicitement la reformulation par LLM et **l'envoi
à un fournisseur de LLM**. Avec l'API Claude, la question et les extraits VIDAL partent chez Anthropic (hors
d'Algérie). Tant que cette autorisation n'est pas écrite :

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
- Rattache chaque produit de la nomenclature à sa fiche : produit → commonnamegroup (liaison VIDAL existante,
  `vidal_link`) → VMP (table VIDAL à confirmer, voir « À sonder »). Produit sans fiche : « fiche non disponible ».
- Écrit `fiches-AAAA-MM-vidal-LIVRAISON.sqlite` (lien stable `~/synapse-donnees/fiches.sqlite`, comme l'analyse) avec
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

## À sonder sur le serveur (avant le plan)

1. Le dossier des `vmp_<id>.html` et leur nombre.
2. La table VIDAL de la ligne `153,"tianeptine sodique * 12,5 mg ; voie orale ; cp",…,1` (nom et colonnes) et le
   lien VMP ↔ commonnamegroup ↔ produits.
3. La licence VIDAL : autorisation écrite d'envoi à un fournisseur de LLM (sinon : extraits seuls, ou modèle local).

## Hors périmètre

Traduction arabe des fiches, questions sans ordonnance, mémoire de conversation, lecture d'ordonnance par photo.
