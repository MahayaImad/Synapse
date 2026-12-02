# Plan — Analyse des interactions (VIDAL)

Conception : `docs/superpowers/specs/2026-12-02-analyse-interactions-design.md`. TDD, tests sur base VIDAL factice.

1. **Voies** — `voie_de_forme`, `voies_vidal` ; tests unitaires + non-régression sur les formes réelles
   (`app/assets/nomenclature/nomenclature.sqlite`, au plus 21 inconnues).
2. **Index VIDAL** — `IndexGroupes.load(vidal.db)` : par groupe, molécules de base, voies, doses, classes ; classes et
   interactions dédoublonnées ; info de version.
3. **Liaison produit** — `lier_produit(dci_mols, dosage, forme, index)` → `LiaisonProduit(statut, methode, classes,
   groupes, voie, non_couverts)` : composition exacte, voie compatible, voie unique, composants, dosage, union.
4. **Décisions** — `decisions-produits.yaml` (clé `code_dci|dosage|forme`) appliquées avant les règles.
5. **Publication** — `publier(vidal, nomenclature, liaison_dci, decisions, sortie)` → SQLite dérivé + rapport des
   produits à vérifier (`produits-a-verifier.tsv`).
6. **Analyse** — `analyser(base, ids)` → alertes, non vérifiables, inconnus.
7. **CLI** — `vidal publier`, `analyse` (résolution par la recherche de la nomenclature).
8. **Vérification** — suite complète ; consignes pour l'exécution sur le serveur.
