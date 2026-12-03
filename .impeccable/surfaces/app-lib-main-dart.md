---
version: 1
slug: "app-lib-main-dart"
primary_target: "app/lib/main.dart"
related_targets: []
---

# Surface : app Android — recherche et fiche produit

Mode : Operate. Utilisateur : pharmacien ou assistant au comptoir, téléphone tenu d'une main. Tâche : retrouver le produit exact d'une ordonnance, lire son statut, trouver un équivalent substituable. Fréquence : des dizaines de fois par jour, par recherches de quelques secondes.

## Direction contract

THESIS: Un outil de comptoir sobre et lisible, aux couleurs de Synapse (palette décidée par l'utilisateur le 2026-12-03), où le statut réglementaire (retiré, non renouvelé, en vigueur) et, demain, la gravité des interactions restent l'information la plus visible. Refuse le « dashboard santé » bariolé et toute ressemblance d'identité avec la CNAS ou VIDAL.

OWN-WORLD: Bandeau et barre du bas bleu acier #355872 ; fond blanc cassé #F7F8F0, cartes blanches arrondies (16 dp) à ombre douce ; champs blancs à contour #6494BA ; bleu ciel #9CD5FF pour « + », pastilles et onglet actif ; icône blanche dans un carré d'accent vif devant chaque information (#2F80ED, #00A391, #7C5CFF, #2E9E4F, #0891B2 — jamais pour un risque) ; Nunito 400–800, chiffres tabulaires ; sombre : gris ardoise, bandeau #1E3242, actions bleu ciel. Couleurs de risque réservées : CI rouge, AD orangé, PE ambre (aussi « non renouvelé »), APC gris, toujours avec sigle ou libellé.

STORY: Le pharmacien tape quelques lettres dans le champ blanc du bandeau, voit dans une carte blanche marque, dosage, forme et statut, ouvre la fiche dans le même onglet (la barre reste) : statut d'abord, et s'il est retiré, équivalents en vigueur de même dosage juste en dessous.

FIRST VIEWPORT: Bandeau bleu acier portant le champ blanc (loupe, focus au lancement) ; version de la nomenclature dessous ; résultats dans une carte blanche, statut à droite pour tout produit non en vigueur ; barre du bas Accueil / Recherche / Analyse / À propos.

FORM: direction fixée par l'utilisateur (maquettes validées `docs/maquettes/`, palette du 2026-12-03) — prime sur le tirage ; seed:fe769b877b18a4ee (dernier tirage avant la décision de l'utilisateur).

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
