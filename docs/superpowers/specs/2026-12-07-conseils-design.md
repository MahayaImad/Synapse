# Conception — Conseils associés à l'ordonnance

Demande du pharmacien (2026-12-07) : afficher, pour chaque médicament de l'ordonnance, les conseils à donner au
patient (prise, alimentation, soleil, conduite, signes d'alerte, surveillance, grossesse), tirés des fiches VIDAL.

Décisions du pharmacien :

- **Source** : les fiches VIDAL déjà sous licence ; la licence n'interdit ni la reformulation pour le patient ni la
  traduction en arabe (confirmé par le pharmacien le 2026-12-07).
- **Version de démonstration** : les conseils sont **publiés sans validation préalable** par le pharmacien ; ils
  portent le statut « à valider » et seront validés pour la version finale.

## 1. Règles (CLAUDE.md, licence VIDAL)

- Claude **reformule** des passages VIDAL en langage patient ; il n'ajoute rien. Chaque conseil cite ses passages
  (« © VIDAL — fiche VMP …, révision du … ») et s'ouvre sur eux.
- La **vérification automatique** d'Axone s'applique à chaque conseil en français (nombres, termes de gravité et de
  conduite, négations, formules rassurantes, noms) : un conseil qui dit autre chose que ses passages n'est pas
  publié. Elle ne coûte aucun travail au pharmacien et reste active en démonstration.
- **Statut visible** : tant qu'un conseil n'est pas validé, l'app affiche « Conseil généré à partir de VIDAL, à
  valider » ; le pharmacien reste seul juge au comptoir. Rien n'est remis au patient en démonstration (pas de partage
  ni d'impression des conseils non validés).
- **Aucune génération au comptoir** : les conseils sont rédigés à l'avance, par lots, sur le serveur. Au comptoir,
  Synapse affiche des textes déjà publiés : même réponse pour tous, rapide, sans appel à Claude.
- Aucune donnée patient : la génération ne reçoit que des passages VIDAL d'un groupe DCI.

## 2. Sources : rubriques des fiches VIDAL

Relevé sur la livraison de novembre 2026 (nombre de passages) :

| Rubrique | Passages | Thèmes de conseil |
| --- | --- | --- |
| Information des professionnels de santé et des patients | 12 750 | tous thèmes |
| Modalités d'administration du traitement | 20 315 | **prise** (repas, à jeun, dilution, heure, ne pas croquer) |
| Mesures à associer au traitement | 9 290 | **mesures** (hydratation, soleil, régime, contraception) |
| Interactions alimentaires, phytothérapeutiques et médicamenteuses | 5 405 | **alimentation** (alcool, pamplemousse, plantes) |
| Traitement à arrêter définitivement en cas de… | 8 459 | **alerte** (« consultez si… ») |
| Surveillances du patient | 11 094 | **surveillance** |
| Grossesse et allaitement ; Fertilité et grossesse | 15 404 | **grossesse** |
| Précautions ; Risques liés au traitement (passages contenant somnolence, vigilance, conduite, machines, photosensibilisation, soleil) | — | **conduite**, **soleil** |

Hors démonstration : **conservation** (propre à chaque produit, absente des fiches par groupe DCI).

## 3. Génération (serveur, par lots)

Commande `synapse-admin vidal conseils --fiches … --analyse …` :

1. **Groupes** : groupes DCI reliés à au moins un produit de la nomenclature (fichier d'analyse publié), les produits
   en vigueur d'abord ; option `--limite N` et reprise là où le lot s'est arrêté (un groupe déjà publié pour la même
   livraison VIDAL n'est pas regénéré).
2. **Passages** : ceux des rubriques du § 2 (règles fixes sur la rubrique et, pour conduite et soleil, sur les mots),
   numérotés, texte VIDAL exact.
3. **Claude** (modèle configurable, défaut : le plus capable du moment ; sortie JSON par schéma) reçoit les passages
   et rend au plus 6 conseils :
   `{theme, texte_fr, texte_ar, sources: [numéros de passages]}` — `theme` ∈ prise, alimentation, mesures, conduite,
   soleil, alerte, surveillance, grossesse ; `texte_fr` : une ou deux phrases courtes, langage patient, termes et
   nombres de VIDAL ; `texte_ar` : traduction en arabe standard du texte français (pas d'ajout).
   Aucun passage sur un thème : pas de conseil sur ce thème (jamais de conseil générique).
4. **Vérification automatique** : chaque `texte_fr` contre ses passages (règles d'Axone) ; `texte_ar` : mêmes
   nombres que `texte_fr` (chiffres latins ou arabes). Conseil refusé : renvoyé une fois à Claude avec le motif
   (comme Axone), puis retiré s'il reste hors règle. Le journal compte les refus par motif.
5. **Publication** dans `conseils-vidal-<livraison>.sqlite` :
   - `conseil(groupe, ordre, theme, texte_fr, texte_ar, sources JSON (identifiants de passages), statut, modele,
     genere_le, valide_par, valide_le)` — `statut` : `a_valider` (démonstration) | `valide` | `rejete` ;
   - `meta` : livraison et date VIDAL, version du schéma, modèle.
   Le fichier est rattaché à la livraison VIDAL : une nouvelle livraison relance la génération des groupes dont les
   passages ont changé.

Le coût et la durée sont mesurés sur 20 groupes avant de lancer tout le lot ; le lot complet tourne en tâche de fond
(journal de progression, reprise possible).

## 4. API : `POST /v1/conseils`

Entrée : `{produits: [identifiants]}` (1 à 30). Sortie, par produit : marque, groupes DCI, conseils
`{theme, texte_fr, texte_ar, statut, sources: [{texte, contexte, rubrique, citation}]}`, puis `inconnus`,
`sans_conseil` (produit sans fiche ou sans passage utile), `source` (« © VIDAL, livraison … »), `avertissement`.
Conseils identiques dans plusieurs groupes d'un même produit : affichés une fois. Option serveur
`SYNAPSE_CONSEILS_NON_VALIDES` (défaut : oui en démonstration, non en version finale) : sans elle, seuls les conseils
`valide` sont servis.

## 5. App : onglet « Conseils » de l'Analyse

- Quatrième onglet après Effets indésirables ; chargé à l'ouverture, tenu à jour avec l'ordonnance (comme les effets).
- Par médicament : carte avec les conseils rangés par thème (icône et libellé : Prise, Alimentation, Mesures,
  Conduite, Soleil, Signes d'alerte, Surveillance, Grossesse).
- Bascule **Français / العربية** (texte arabe de droite à gauche).
- Chaque conseil : numéro de renvoi qui ouvre la fiche VIDAL au passage (comme Axone).
- Bandeau « Conseils générés à partir de VIDAL, à valider » tant qu'un conseil affiché n'est pas validé ;
  « © VIDAL, livraison … » en pied.
- Produit sans conseil : « Pas de conseil VIDAL pour ce médicament » (jamais « aucun conseil nécessaire »).

## 6. Version finale (hors démonstration)

- Écran de validation du back-office : par groupe, conseils avec leurs passages ; valider, corriger (texte FR et AR),
  rejeter ; validation signée et datée ; priorité aux DCI les plus délivrées.
- Serveur en mode « validés seulement » ; partage ou impression d'une fiche conseils pour le patient (FR/AR),
  seulement à partir des conseils validés.
- Conservation par produit (source à définir).

## 7. Étapes

1. Extraction des passages par thème et vérification automatique (tests sur fiches FICTIVES).
2. Génération par lots, mesure sur 20 groupes (coût, durée, part de refus), puis lot complet.
3. `POST /v1/conseils` (tests, contrat partagé avec l'app).
4. Onglet Conseils (tests, captures clair / sombre / police 200 % / arabe, grille d'audit), APK.
