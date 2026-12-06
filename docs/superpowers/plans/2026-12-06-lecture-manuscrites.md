# Plan — Lecture des ordonnances manuscrites

Spécification : `docs/superpowers/specs/2026-12-05-lecture-ordonnances-design.md` (validée le 2026-12-05).
Lecture des imprimées sur le téléphone : livrée (plan `2026-12-05-lecture-imprimees.md`), validée sur ordonnance
fictive le 2026-12-06.

Choix du pharmacien (2026-12-06) : **modèle de vision hébergé sur le serveur en Algérie d'abord** ; Claude (API)
seulement en comparaison sur le banc.

## Principe

Le modèle de vision **lit** (texte de chaque ligne, 1 à 3 lectures du nom, dosage, forme, posologie tels
qu'écrits), la **nomenclature décide** (mêmes règles que pour les imprimées : candidats, filtre dosage et forme,
statut), le **pharmacien valide** (même écran). Le modèle ne fait qu'un second geste : choisir parmi les candidats
réels ou répondre « incertain ».

## Matériel

Serveur imadsrv : RTX 5080, 16 Go. Modèles de vision tenant dans 16 Go : famille 7–8 milliards de paramètres
(par ex. Qwen3-VL-8B, en 8 bits ou 4 bits). Les 30 milliards et plus ne tiennent pas. Le GPU sert aussi aux
entraînements : mesures et service à planifier quand il est libre (ou modèle chargé à la demande).

## Étapes

1. **Jeu d'essai (pharmacien).** 20 puis 50 ordonnances manuscrites réelles, masquées, annotées dans `bench/data/`
   (ignoré par git) : lignes écrites, `ecrit_en` (marque | dci), produit attendu (marque) ou `code_dci` + dosage
   (DCI), et `lu` : la ligne telle que le pharmacien la lit (sert à mesurer la recherche seule).
2. **Recherche des candidats, côté serveur et banc (cette étape).**
   - Portage Python de la reconnaissance de l'app (`app/lib/lecture/`) dans `backend/src/synapse_admin/lecture.py`
     (sera utilisée par `/v1/lecture`) : normalisation, appariement des noms, index, reconnaissance.
   - Parité garantie par des cas partagés : le backend génère `app/test/fixtures/lecture_cases.json` sur la
     nomenclature de test ; l'app vérifie qu'elle donne les mêmes résultats (comme `search_cases.json`).
   - Banc : candidats tirés de cette reconnaissance (remplace `linking.py`, qui ne trouvait que les noms commençant
     comme la lecture) ; annotation `ecrit_en`, `code_dci`, `lu` ; **mode sans modèle** : rappel des 10 candidats
     et statut, à partir des lignes `lu` (objectif ≈ 98 %), séparés par marque / DCI.
3. **Comparaison des moteurs sur le banc.** Modèle de vision local (Ollama ou vLLM sur imadsrv), puis Claude sur
   lignes recadrées et masquées pour comparaison. Mesures : produit exact, incertain, **erreur assurée (cible 0)**,
   posologie, temps par ordonnance, mémoire. Lecture en deux passages : lecture brute (`lectures_nom` 1 à 3), puis
   choix fermé sur l'image de la ligne. Seuils de décision fixés pour 0 erreur assurée.
4. **Serveur : `POST /v1/lecture`.** Image recadrée et masquée → lignes (texte lu, posologie, candidats, statut).
   Traitement en mémoire, aucune image ni texte conservé ou journalisé. Délai et file d'attente si le GPU est
   occupé.
5. **App.** Masquage au doigt (nom du patient) et cadrage de la zone des médicaments avant envoi ; image
   recalculée sans métadonnées. Lecture sur le téléphone d'abord ; si peu de lignes sont reconnues (manuscrite
   probable), proposition « Lire l'écriture (serveur) ». Même écran de validation.
6. **Dictionnaire des écritures.** Corrections du pharmacien → alias (graphie → marque ou DCI), sans donnée
   patient ; local tout de suite, partagé après validation.
7. **Validation.** Cibles du cahier des charges sur les manuscrites : produit exact ≥ 85 %, le reste « incertain » ;
   **0 erreur assurée** ; puis pilote en officine.
