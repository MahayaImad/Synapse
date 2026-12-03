# Ledger — plan: docs/superpowers/plans/2026-12-03-theme-palette.md
Vérification : Flutter 3.50.1 (Dart 3.14.0) installé dans la session cloud ; flutter analyze sans erreur ni avertissement (infos de dépréciation de package:flutter/material.dart seulement) ; flutter test → 159 passed.
Task 1: complete (commit ef997a9) — Nunito ExtraBold 800, instance statique wght=800 de Nunito 3.602 (même méthode que 400–700)
Task 2: complete (commit e2d3826) — jetons ; Ruling: turquoise #00A896 → #00A391 (icône blanche 2,98:1 → 3,2:1)
Task 3: complete (commit 582dd14) — composants ; Ruling (utilisateur) : contour de champ #7AAACE → #6494BA (2,5:1 → 3,2:1)
Task 4: complete (commit f3dcaa9) — coque ; Ruling: l'app démarre sur Recherche tant que l'Accueil n'existe pas ; menu « ⋮ » retiré
Task 5: complete (commit 9a13487) — écrans ; Ruling: SearchBar remplacée par TextField (zone touchable sans libellé)
Task 6: complete (commit 62db773) — captures régénérées et relues ; Ruling: jetons headerFieldBorder/headerFocus (champ et focus invisibles en sombre) ; mode sombre validé par l'utilisateur
Task 7: complete (commit 554eea8) — audit manuel (plugin Impeccable absent) ; Ruling: valeurs codées forcées en gauche-à-droite (bidi réordonnait les codes en RTL)
Task 8: partiel — analyse et tests verts ici ; Ruling: dl.google.com refusé (403) par le réseau de l'environnement → pas de SDK Android, pas d'APK ; essai sur téléphone à faire par l'utilisateur (flutter run --release) — coût : rendu réel sur appareil non vérifié
Note : captures produites avec Flutter 3.50.1 ; sur une autre version, régénérer (flutter test --update-goldens).
