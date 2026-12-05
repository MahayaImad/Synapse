# Plan — Lecture des ordonnances imprimées sur le téléphone

Spécification : `docs/superpowers/specs/2026-12-05-lecture-ordonnances-design.md` (validée le 2026-12-05).
Choix du pharmacien : commencer par les **ordonnances imprimées, lues sur le téléphone** (aucune image ne quitte
l'appareil, aucun LLM).

## Ce que livre cette étape

Bouton « Photo d'ordonnance » de l'Analyse → photo ou image de la galerie → lecture du texte sur le téléphone
(Google ML Kit, hors connexion) → reconnaissance des lignes dans la nomenclature embarquée (règles, § 4 étapes 2,
3 et 5 de la spécification) → écran de validation (§ 4 étape 6) → produits confirmés ajoutés à l'ordonnance.

Différences avec la chaîne complète (manuscrites, plus tard) : pas de modèle de vision, donc pas d'étape 4 (choix
fermé) ; la décision est entièrement déterministe et plus prudente (« à confirmer » dès qu'il y a un doute). La
posologie est affichée telle que lue (texte), sans structuration dans cette étape.

## Règles

- L'image et le texte lu restent **en mémoire sur le téléphone** ; le fichier temporaire de la photo est supprimé
  dès la lecture ; rien n'est enregistré ni envoyé (le texte contient le nom du patient).
- Aucun produit n'entre dans l'ordonnance sans confirmation du pharmacien.
- Ligne écrite en **DCI** : jamais de marque choisie par Synapse ; le pharmacien choisit parmi les équivalents
  (même code DCI, même dosage).

## Architecture (app)

`lib/lecture/` (Dart pur, testé sans téléphone) :

| Fichier | Rôle |
| --- | --- |
| `normalisation.dart` | quantités (1 g = 1000 mg, associations « 1G/125MG »), familles de formes (libellés de la nomenclature et abréviations : cp, gél, sp, sach, suppo, amp, inj, coll…), clé de nom |
| `index_noms.dart` | index construit depuis la nomenclature embarquée : marques et DCI (y compris composées, substances dans n'importe quel ordre), avec leurs présentations / groupes (code DCI + dosage) |
| `appariement.dart` | distance d'édition avec confusions de lecture (O/0, I/l/1, S/5, B/8, rn/m, cl/d, vv/w…), recherche du meilleur nom dans une ligne (fenêtres de 1 à 4 mots), abréviations |
| `reconnaissance.dart` | ligne de texte → nom (marque ou DCI), candidats filtrés par dosage et forme, statut identifié / à confirmer / incertain |
| `lecture.dart` | lignes OCR (texte + cadre) → lignes de prescription : une ligne qui contient un nom ouvre une prescription, les suivantes sans nom s'y rattachent (posologie), l'en-tête est ignoré |
| `lecteur_texte.dart` | interface de lecture d'image ; implémentation ML Kit ; faux lecteur pour les tests |

`lib/ui/lecture/` : choix de la source (appareil photo, galerie), écran « Lecture en cours », écran de validation
(carte par ligne : découpage de l'image, statut, proposition, « Autres », « Chercher », « Ignorer » ; bouton
« Ajouter N médicaments »).

## Tâches (TDD)

1. **Normalisation** : quantités, familles de formes, clé de nom. Tests sur des libellés réels de la nomenclature
   (« COMRPIME », « POUDRE POUR SOLUTION BUVABLE EN SACHET DOSE »…).
2. **Appariement** : distance avec confusions, seuils par longueur, fenêtres de mots, mots courants exclus
   (posologie, en-têtes). Tests : « DOLIPRANE », « D0LIPRANE », « AUGMENTlN », « CLAMOXYL » vs « CLAMOXIL ».
3. **Index et reconnaissance** sur la nomenclature de test (`test/fixtures/nomenclature-test.sqlite`) : marque
   seule, marque + dosage, marque + dosage + forme, DCI, DCI composée dans l'autre ordre, nom inconnu, homonyme
   marque/DCI ; statut attendu pour chaque cas.
4. **Lecture d'une ordonnance** : regroupement des lignes, en-tête ignoré, posologie rattachée ; cas tirés
   d'ordonnances imprimées **fictives** (aucune donnée réelle dans le dépôt).
5. **Dépendances** : `google_mlkit_text_recognition`, `image_picker` ; Android (permissions, taille de l'APK).
6. **Écrans** : source, lecture en cours, validation ; ajout à l'ordonnance ; suppression du fichier temporaire.
   Tests de widgets avec le faux lecteur, captures (clair, sombre, police 200 %, droite à gauche), grille d'audit.
7. **APK** et essai par le pharmacien sur de vraies ordonnances imprimées ; les seuils de décision sont ajustés
   sur ses retours (cas mal reconnus décrits sans donnée patient).

## Mesure

Sur téléphone, le pharmacien note pour chaque ordonnance : lignes identifiées justes, à confirmer, incertaines,
**erreurs assurées (cible 0)**. Le banc (`bench/`) recevra ensuite la même reconnaissance (portage Python, parité
par cas partagés, comme la recherche) pour mesurer en série.
