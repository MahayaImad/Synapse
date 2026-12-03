# Plan — Thème commun (palette, Nunito, barre de navigation)

Référence visuelle : `docs/maquettes/` (copie des maquettes validées le 2026-12-03,
https://claude.ai/artifact/S8yofEhUqvKagnpU2qpViY). Décisions de marque : `PRODUCT.md` § Brand Commitments.
Méthode : TDD (`flutter test`), passage `impeccable` (audit + RTL arabe) avant de conclure.

Hors périmètre : écrans de l'analyse, accueil à tuiles, appel de l'API, HTTP en clair sur le réseau local
(plan suivant). Ce plan ne change que l'apparence et la structure de navigation de l'existant
(Recherche, Fiche, À propos).

## Jetons

| Rôle | Clair | Sombre (dérivé, à valider à l'écran) |
| --- | --- | --- |
| Bandeau, bouton principal, onglet actif, liens (`primary`) | `#355872` | bandeau `#1E3242`, action `#9CD5FF` |
| Texte sur primaire | `#FFFFFF` | `#0F1E2A` |
| Contour de champ | `#7AAACE` | `#4F7B9C` |
| Bouton « + », pastille, élément actif de la barre (`secondaryContainer`) | `#9CD5FF` / texte `#17293A` | `#2C4A63` / texte `#E3EEF6` |
| Fond (`surface`) | `#F7F8F0` | `#1B1F25` (inchangé) |
| Cartes (`surfaceContainerLowest`) | `#FFFFFF` | `#262B33` (inchangé) |
| Texte / texte secondaire | `#17293A` / `#4A5A68` | `#E3E6EB` / `#AEB7C2` |
| Séparateurs (`outlineVariant`) | `#DCE6EC` | `#353B45` |
| Accents vifs (jamais pour un risque) | `#2F80ED` `#00A896` `#7C5CFF` `#2E9E4F` `#0891B2` | mêmes teintes, éclaircies si contraste < 3:1 |
| Gravité CI / AD / PE / APC (pastille, fond, texte) | voir `PRODUCT.md` | fonds sombres de même teinte |

Le mode sombre n'a pas de maquette : il est dérivé (même structure, bandeau foncé, actions bleu ciel) et sera
montré en capture pour validation.

## Étapes

1. **Police** — ajouter `Nunito-ExtraBold.ttf` (poids 800, titres et pastilles) depuis le dépôt Google Fonts
   (licence OFL déjà présente), le déclarer dans `pubspec.yaml` et dans `test/flutter_test_config.dart`.
2. **Jetons** — dans `lib/ui/theme.dart` : constantes `SynapsePalette`, nouveau `fallbackScheme` (clair et sombre),
   extensions `AccentColors` (5 accents) et `SeverityColors` (CI, AD, PE, APC : pastille, fond, texte).
   Tests d'abord (`test/ui/theme_test.dart`) : valeurs exactes en clair ; contrastes ≥ 4,5:1 pour tout texte sur
   son fond (y compris texte blanc sur chaque pastille de gravité et sur `#355872`), ≥ 3:1 pour contours et icônes ;
   accents différents des teintes de gravité. Les anciens tests « direction El Hana » (teinte azur, saturation)
   sont remplacés par ceux de la nouvelle palette.
3. **Composants** — `buildTheme` : AppBar `#355872` titre blanc centré en Nunito 800 ; champs à contour
   `#7AAACE` arrondis 24 ; `FilledButton` primaire ; `IconButton.filledTonal` bleu ciel pour « + » ;
   `NavigationBar` sur fond `#355872`, indicateur `#9CD5FF`, libellés blancs ; `SnackBar` `#17293A` ;
   `TabBar` souligné `#355872`. Statut « non renouvelé » : garder l'ambre `StatusColors`, recalé sur la gravité PE
   pour ne pas créer une 5ᵉ teinte proche.
4. **Coque de navigation** — `lib/ui/shell.dart` : `NavigationBar` à 4 destinations (Accueil, Recherche, Analyse,
   À propos), `IndexedStack` pour garder l'état de la recherche. Accueil et Analyse : écrans temporaires
   « bientôt » jusqu'au plan suivant. `main.dart` démarre sur la coque ; la fiche produit garde la barre (route
   imbriquée dans l'onglet Recherche). Tests : 4 destinations libellées, l'onglet actif est annoncé
   (`selected`), la recherche garde sa saisie après un aller-retour vers À propos, cibles ≥ 48 dp.
5. **Écrans existants** — Recherche, Fiche, À propos passent aux jetons : aucune couleur codée en dur hors
   `theme.dart` (test : recherche de `Color(0x` dans `lib/ui/` hors `theme.dart`). Fiche : icônes d'information
   dans des carrés d'accent vif comme la maquette C. Recherche : donner un libellé à la zone touchable de la
   `SearchBar` (signalée sans libellé par `labeledTapTargetGuideline` à l'étape 4).
6. **Captures (goldens)** — régénérer toutes les captures (`flutter test --update-goldens`) sur la machine de
   développement, puis les relire une par une contre les maquettes ; ajouter clair/sombre de la coque et une
   capture à 130 % de texte.
7. **Impeccable** — `/impeccable audit` sur Recherche, Fiche, À propos et la coque ; vérifier l'arabe (RTL) :
   barre de navigation inversée, flèches retournées, aucune marge gauche/droite en dur (`EdgeInsetsDirectional`).
8. **Vérification** — `flutter analyze` sans avertissement, `flutter test` vert, essai sur téléphone Android ;
   mise à jour de `PRODUCT.md` si le mode sombre est ajusté.

## Contraintes

- Flutter n'est pas installé dans l'environnement cloud de Claude : `flutter test` et les captures tournent sur la
  machine de l'utilisateur ; chaque étape fournit les commandes à lancer.
- Couleurs de gravité réservées au risque, toujours accompagnées du sigle ou du libellé.
- Pas d'identité CNAS ni VIDAL (inspiration seulement).
