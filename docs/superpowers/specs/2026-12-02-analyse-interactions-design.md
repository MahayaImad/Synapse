# Conception — Analyse des interactions (VIDAL)

Date : 2026-12-02 · Statut : approuvé le 2026-12-02 (« SQLite dérivé, API au jalon suivant, vas-y »)
Phase 2, sous-projet 1. Prérequis : liaison DCI → molécules VIDAL validée (`nomenclature/vidal/liaison-dci.yaml`).

## 1. Intention

Une liste de produits de la nomenclature algérienne (issue de la lecture d'ordonnance ou d'une saisie) devient une
liste d'alertes d'interaction sourcées : niveau VIDAL, risque, conduite à tenir, classes en cause, version de la source.
Tout est décidé par des données et des règles déterministes ; aucun LLM ; le pharmacien décide.

## 2. Objectifs / non-objectifs

**Objectifs**
- Forme algérienne → voie VIDAL (règles par mots-clés, testées sur les 1 338 formes réelles : 21 restent inconnues).
- Produit → groupes de DC VIDAL de même composition (molécules de base) et de voie compatible → classes d'interaction.
- Fichier SQLite dérivé par publication : `analyse-<nomenclature>-vidal-<livraison>.sqlite`, sur le serveur seulement.
- Moteur `analyser(produits)` + commande `synapse-admin analyse` pour tester.

**Non-objectifs (jalons suivants)** : API FastAPI, écran de l'app, contre-indications, posologies, effets indésirables,
doublons thérapeutiques.

**Anti-objectifs**
- Afficher « aucune interaction » pour un produit absent de VIDAL : il est « non vérifiable ».
- Une alerte sans sa source et sa version.
- Embarquer du contenu VIDAL dans l'app (licence de recherche).

## 3. Données VIDAL utilisées (constatées par la sonde)

- `commonnamegroup` (5 614) : nom « molécule * dose ; voie … ; forme » ; 1 543 sans classe d'interaction.
- `commonnamegroup_composition` : molécules **au niveau du sel** (« salbutamol sulfate ») → comparer les molécules de base
  (`molecule.basemoleculeId`).
- `commonnamegroup_druginteractionclass`, `druginteractionclass` (697 classes, 93 dépendent de la voie).
- `interaction` (5 768 lignes, chaque couple présent dans les deux sens → dédoublonner) ; `severity` gardée telle quelle :
  40 contre-indication · 30 association déconseillée · 20 précaution d'emploi · 10 à prendre en compte
  (20 et 10 confirmés le 2026-12-02 dans VIDAL Mobile : LOMAC + PLAVIX, ALDACTONE + TRIATEC).
- `database_info` : date et numéro de livraison, cités dans chaque alerte.

## 4. Liaison produit → classes

Pour chaque produit (les produits de même DCI + dosage + forme partagent le résultat) :
1. Molécules : composants de la DCI dans `liaison-dci.yaml` → molécules de base. Un composant « aucune » rend le produit
   **partiel** (ses autres composants sont analysés, le composant manquant est signalé).
2. Voie : `voie_de_forme(forme)`.
3. Candidats : groupes VIDAL dont l'ensemble des molécules de base est identique et dont une voie est compatible.
   - voie inconnue : si tous les groupes de même composition ont une seule voie, on la prend (méthode `voie_unique`),
     sinon « à vérifier » ;
   - aucun groupe de même composition (association non commercialisée en France) : union des classes des groupes
     **mono-composant** de chaque molécule, même voie (méthode `composants`).
4. Classes : si tous les candidats ont les mêmes classes → **sûr** ; sinon le dosage départage (quantité + unité
   comparées à `perVolume` de la molécule) ; s'il ne suffit pas → **à vérifier**, et l'analyse prend l'**union** des
   classes (mieux vaut une alerte de trop qu'une alerte manquée).
5. Décisions de l'administrateur : `nomenclature/vidal/decisions-produits.yaml`
   (`code_dci|dosage|forme` → liste d'identifiants de groupes VIDAL ou `aucun`, avec `par`, `le`, `raison`).

## 5. Fichier dérivé

```
meta(cle, valeur)                       nomenclature, vidal_date, vidal_livraison, publie_le
produit(id, marque, dci, dosage, forme, voie, statut, methode, couverture, non_couverts)
produit_classe(produit_id, classe_id)
classe(id, nom)
interaction(classe_a, classe_b, gravite, risque, conduite)    classe_a < classe_b, sans doublon
```
`couverture` : `complet` · `partiel` · `aucun` (absent de VIDAL ou sans groupe).

## 6. Analyse

`analyser(base, [produit_id…])` → `alertes` (couple de produits, gravité + libellé, risque, conduite, classes en cause,
source), triées par gravité décroissante, une alerte par couple de produits et par interaction ; `non_verifiables`
(produits `aucun` ou `partiel`, avec les composants manquants) ; `inconnus` (identifiants absents de la base).

CLI : `synapse-admin vidal publier --vidal … [--nomenclature …]` ; `synapse-admin analyse "AUGMENTIN 1G" "…" --base …`
(chaque texte est résolu par la recherche de la nomenclature ; le produit retenu est affiché).

## 7. Vérification

TDD sur une mini-base factice au schéma VIDAL (aucune donnée VIDAL dans le dépôt) : voies, sels, voie inconnue,
composants, dosage, union, dédoublonnage, produits non couverts, décisions. Les 1 338 formes réelles : test de
non-régression (au plus 21 inconnues). Contrôle final par l'utilisateur sur la vraie base (serveur).
