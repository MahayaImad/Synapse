# Conception — Lecture des ordonnances photographiées

Demande du pharmacien (2026-12-05) : fixer une méthode de lecture des ordonnances, imprimées et manuscrites, qui
exploite le fait que **la liste des médicaments possibles est fermée** (nomenclature nationale), et qui traite les
deux façons d'écrire : **nom commercial** (marque) ou **DCI** (nom commun). Cahier des charges, phase 1, étapes 1 à 5.

Statut : **à valider par le pharmacien** avant toute modification du banc ou de l'app.

## 1. Principe

**Le LLM lit, la nomenclature décide, le pharmacien valide.**

La lecture n'est pas une transcription libre : c'est la reconnaissance d'un élément d'une liste connue. Le modèle de
vision recopie ce qu'il voit ; des règles déterministes cherchent dans la nomenclature les candidats compatibles ;
le modèle choisit seulement parmi eux ou répond « incertain » ; une règle fixe décide ce qui est proposé ; le
pharmacien confirme chaque ligne.

Règles inchangées (CLAUDE.md, cahier des charges) :

- aucun produit, dose ni posologie produit par le LLM hors de ce qui est écrit ; un produit choisi appartient
  toujours à la liste des candidats réels ;
- en cas de doute : « incertain », jamais un choix ; une erreur assurée est pire qu'un « incertain » (cible 0) ;
- seule la photo masquée (ou les seules lignes de médicaments) quitte le téléphone ; photos non conservées ;
  données de santé hébergées en Algérie ; tout envoi hors d'Algérie suppose l'autorisation ANPDP.

## 2. Le vocabulaire fermé, en chiffres

Nomenclature embarquée (version 2026-08) :

| Élément | Nombre | Conséquence pour la lecture |
| --- | --- | --- |
| Produits (présentations) | 9 551 | jamais cherchés directement |
| Marques distinctes | 6 585 | premier niveau quand le médecin écrit une marque |
| DCI distinctes | 2 244, dont 494 associations (« A / B ») | premier niveau quand il écrit une DCI |
| Codes DCI (même DCI, même forme) | 3 099, 3 produits en moyenne, 40 au plus | avec le dosage : résultat d'une ligne écrite en DCI |
| Présentations par marque | 1,45 en moyenne, 15 au plus ; 4 662 marques n'en ont qu'une | le dosage et la forme tranchent presque toujours |
| Libellés de forme | 1 338 (variantes et fautes : « COMRPIME ») | à regrouper en familles de formes |

La difficulté est donc presque entièrement dans le **nom** (6 585 marques ou 2 244 DCI) ; une fois le nom reconnu,
le choix de la présentation se fait parmi très peu de lignes.

## 3. Marque ou DCI : deux résultats différents

| Le médecin écrit | Exemple | Résultat de la ligne | Qui fixe le produit délivré |
| --- | --- | --- | --- |
| Marque | « Clamoxyl 1g » | **produit exact** (marque, dosage, forme) | Synapse propose, le pharmacien confirme |
| DCI | « Amoxicilline 1g cp » | **groupe** : même code DCI (DCI + forme) et même dosage | le pharmacien, parmi les équivalents en vigueur |

- Le type est établi **par règle** : le nom lu est comparé séparément aux marques et aux DCI. Si les deux
  correspondent aussi bien (marque homonyme de sa DCI, par ex. « ASPIRINE »), la ligne est traitée comme une marque
  si le dosage et la forme désignent une seule présentation de cette marque, sinon comme une DCI.
- Une ligne en DCI **ne mène jamais à une marque choisie par Synapse** : ce serait un choix que le médecin n'a pas
  fait. L'écran affiche les équivalents en vigueur (fonction existante de l'app : même code DCI, même dosage) ; le pharmacien
  touche celui qu'il délivre.
- Une association écrite en DCI (« amoxicilline + acide clavulanique 1g/125mg ») est comparée aux DCI composées de
  la nomenclature, dans n'importe quel ordre des substances.
- Interactions et effets indésirables (VIDAL) raisonnent par DCI : une ligne en DCI est analysée dès que son groupe
  est validé, avant le choix de la marque.

## 4. Chaîne de lecture

### Étape 0 — Capture (téléphone)

- Contrôle de netteté ; le pharmacien masque le nom du patient (et, de préférence, délimite la zone des lignes de
  médicaments) avant tout envoi.
- **Ordonnance imprimée** : lecture de texte sur le téléphone (Google ML Kit, hors connexion) puis étapes 2 à 6 sur
  la nomenclature embarquée : **aucune image ne quitte l'appareil**. À confirmer par le banc (cible 95 %).
- **Ordonnance manuscrite** : seules les lignes de médicaments (zone recadrée, masques gravés dans les pixels,
  métadonnées supprimées) partent vers le serveur Synapse.

### Étape 1 — Lecture brute (modèle de vision)

Sortie JSON par schéma, pour chaque ligne :

- `texte_brut` : la ligne telle qu'écrite ;
- `lectures_nom` : 1 à 3 lectures possibles du nom, de la plus à la moins probable, sans correction vers un nom
  connu (« CLAMOXYL », « CLAMAXYL ») ;
- `dosage_lu`, `forme_lue` : tels qu'écrits ;
- `posologie` : dose par prise, unité, fréquence (« N/j », « N/sem », « si besoin »), durée, voie — seulement ce
  qui est écrit, sinon `null` ;
- `lisibilite` : claire, douteuse ou illisible.

Et pour l'ordonnance : âge et poids s'ils sont écrits. Le modèle **ne dit pas** si le nom est une marque ou une DCI
et ne nomme aucun produit de la nomenclature.

### Étape 2 — Normalisation (règles)

- Nom : majuscules, sans accents ni ponctuation ; abréviations courantes développées par une table versionnée
  (« AMOX » → AMOXICILLINE, « AUGM » → AUGMENTIN, « PARACET » → PARACETAMOL, « VIT C » → ACIDE ASCORBIQUE…).
- Dosage : quantités converties (1 g = 1000 mg, µg/mcg, UI, ml, %), associations « 1g/125mg » gardées dans
  l'ordre.
- Forme : regroupée en **familles** (comprimé, gélule, sirop/suspension buvable, sachet, suppositoire, injectable,
  collyre, pommade/crème, inhalation…) à partir des 1 338 libellés et des abréviations des médecins (cp, gél, sp,
  sach, suppo, amp, inj, coll…). La posologie oriente aussi (« cuillère » → buvable, « goutte » → gouttes,
  collyre).

### Étape 3 — Candidats (règles, nomenclature)

Deux index de noms : **marques** et **DCI** (y compris composées), plus les **alias validés** (§ 6).

Pour chaque lecture du nom, plusieurs voies de recherche, fusionnées par rang :

1. **ressemblance des lettres** pondérée par les confusions de l'écriture manuscrite (m/n/rn, u/v/w, a/o, e/c,
   cl/d, l/1/I, i/j, ff/H…), poids appris sur les ordonnances annotées ;
2. **début du nom** (le médecin abrège : « Doli », « Augm ») ;
3. **son du mot** (clé phonétique française, pour les fautes d'orthographe) ;
4. **alias validés** (correspondance directe, priorité haute).

Puis **filtre de cohérence** : pour chaque nom candidat, on ne garde que les présentations (marque) ou les groupes
(DCI : code DCI + dosage) dont le dosage et la famille de forme sont compatibles avec ce qui est lu. Un dosage absent ne filtre
pas ; un dosage lu mais inexistant pour ce nom fait baisser le candidat sans l'éliminer (erreur de lecture
possible du dosage).

Sortie : **10 candidats au plus**, chacun étant soit un produit (marque), soit un groupe code DCI + dosage (DCI), avec
son score et ses raisons (nom, dosage, forme).

Les produits retirés restent candidats (l'ordonnance peut être ancienne) mais sont signalés ; s'ils sont choisis,
l'app propose leurs équivalents en vigueur (fonction existante).

### Étape 4 — Choix fermé (modèle de vision, second passage)

Le modèle reçoit **l'image de la seule ligne** et la liste numérotée des candidats (marque ou DCI, dosage, forme,
statut). Il répond une référence de la liste (énumération imposée par le schéma) ou « incertain », avec une raison
courte. Une référence hors liste compte comme « incertain ».

### Étape 5 — Décision (règle fixe)

Une ligne est proposée **identifiée** seulement si toutes ces conditions sont réunies :

- le choix du modèle est aussi le premier candidat du classement déterministe, ou le second à un écart faible ;
- le score du nom dépasse un seuil, avec un écart net sur le candidat suivant de nom différent ;
- dosage et forme compatibles (ou une seule présentation possible) ;
- lisibilité claire ou douteuse (jamais illisible).

Sinon : **à confirmer** (2 ou 3 candidats proposés) ou **incertain** (recherche manuelle préremplie avec la lecture).
Les seuils sont fixés sur le banc pour atteindre 0 erreur assurée, puis gelés et versionnés.

### Étape 6 — Validation (écran de l'app)

- Une carte par ligne : **découpage de l'image de la ligne** à côté de la proposition, pour une comparaison d'un
  coup d'œil ; statut (identifié, à confirmer, incertain) ; posologie lue, modifiable.
- Marque : produit proposé, autres candidats en un geste, « chercher » (recherche existante).
- DCI : groupe proposé puis liste des équivalents en vigueur ; le pharmacien choisit le produit délivré (ou garde le
  groupe pour l'analyse).
- Rien n'entre dans l'ordonnance en cours sans confirmation ; « Tout confirmer » seulement si toutes les lignes sont
  identifiées. Les lignes validées alimentent l'analyse existante (interactions, effets indésirables, Axone).

## 5. Posologie structurée

Lue à l'étape 1 (seulement ce qui est écrit), normalisée par règles (fréquence, durée, unité), jamais calculée.
Phase 3 (pédiatrie) s'appuiera dessus ; aucune vérification de dose dans cette spécification.

## 6. Dictionnaire des écritures (alias)

Chaque correction du pharmacien (« lu CLAMXYL » → CLAMOXYL) crée un alias **nom lu normalisé → marque ou DCI**.

- Aucune donnée patient : seulement la graphie et la cible.
- Sur le téléphone : utilisé tout de suite pour ce pharmacien.
- Partagé : envoyé au serveur, utilisé pour tous **après validation** dans le back-office ; chaque alias garde sa
  source, sa date et la version de nomenclature.
- Un alias ne court-circuite jamais la décision (§ 4, étape 5) : il améliore le classement des candidats.

## 7. Banc d'essai (`bench/`) : modifications

Le banc reste l'outil de mesure ; il est modifié avant tout code de production.

**Garder** : moteurs (Claude API, open-weight, OCR + structuration), masques et recadrage, garde-fou d'envoi hors
d'Algérie, lecture brute, choix fermé avec « incertain », posologie, rapports.

**Changer** :

1. Schéma de lecture : `lectures_nom` (1 à 3) au lieu de `nom_lu`.
2. Recherche des candidats (§ 4, étapes 2 et 3) à la place de `linking.py` actuel, qui ne trouve que les noms
   commençant comme la lecture.
3. Candidats de type produit ou groupe (code DCI + dosage) ; choix fermé adapté.
4. Annotation : `ecrit_en: marque | dci` ; pour une ligne en DCI, `code_dci` et `dosage` attendus (au lieu d'un
   `produit_id` et de `produits_acceptes`). `produits_acceptes` reste pour les marques sans précision (arôme…).
5. Mesures nouvelles :
   - **rappel des candidats** : part des lignes dont la bonne réponse figure dans les 10 candidats (objectif ≈ 98 %,
     mesuré avant tout le reste : le modèle ne peut pas choisir un candidat absent) ;
   - exact, incertain, **erreur assurée (cible 0)**, posologie correcte, séparés par **imprimée / manuscrite** et par
     **marque / DCI** ;
   - temps par ordonnance.
6. Mode « sans modèle » pour l'étape 3 : à partir des lectures annotées à la main, mesurer la recherche seule.

Cibles du cahier des charges : produit exact ≥ 95 % (imprimée), ≥ 85 % (manuscrite, le reste « incertain »),
posologie ≥ 90 %, 0 erreur assurée.

## 8. Hors de cette spécification

Choix du modèle de vision (§ 9), stockage serveur des images (aucun par défaut), vérification des doses (phase 3),
lecture de l'arabe manuscrit, lecture des ordonnances de plusieurs pages.

## 9. Décisions à prendre

1. **Modèle de vision** pour les manuscrites : API (Claude, lignes recadrées et masquées, autorisation ANPDP) ou
   open-weight hébergé en Algérie. La chaîne est identique ; seule l'étape 1 (et 4) change de moteur.
2. **Ordre** : imprimées sur le téléphone d'abord (sans transfert) ou manuscrites d'emblée.
3. **Jeu de test de départ** : 50 ordonnances annotées (25 imprimées, 25 manuscrites, avec des lignes en marque et
   en DCI), puis les 500 du cahier des charges.

## 10. Étapes

1. Validation de cette spécification.
2. Banc : normalisation, recherche des candidats, annotation marque/DCI, rappel des candidats ; mesure sur les
   lectures annotées à la main.
3. Banc : lecture `lectures_nom`, choix fermé produit/groupe, règle de décision ; mesure par moteur.
4. Plan d'implémentation de l'app (capture, ML Kit, écran de validation) et du serveur, à partir des chiffres.
