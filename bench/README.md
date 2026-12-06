# Banc d'essai — lecture des ordonnances (TEMPORAIRE)

Outil jetable pour **choisir** le moteur de lecture (Claude API, modèle open-weight sur serveur en Algérie,
petit modèle « mobile », ou OCR local + structuration du texte). Ce n'est pas du code de production.

## Données de santé : règles

- Les ordonnances réelles vont dans `bench/data/` (**ignoré par git**), jamais ailleurs dans le dépôt.
- Chaque image a un fichier YAML avec ses **masques** (patient, médecin, cachet, téléphone) et, de préférence,
  la **zone** des lignes de médicaments. L'image envoyée est recalculée à partir des pixels : masques gravés,
  recadrage, métadonnées (EXIF, GPS) supprimées.
- Un moteur hors d'Algérie (Claude API) **refuse** toute ordonnance sans masque ni zone.
- Ne partagez pas d'ordonnance non masquée dans une session Claude Code cloud : c'est déjà un transfert.

## Installation

```bash
cd bench
uv sync
uv run python examples/make_examples.py      # 3 ordonnances FICTIVES pour essayer
uv run pytest                                # tests, sans réseau
```

## Annoter une ordonnance réelle

`data/ORD-001.jpg` + `data/ORD-001.yaml` :

```yaml
type: manuscrite                # ou imprimee
masques: [[0.0, 0.0, 1.0, 0.18], [0.55, 0.80, 1.0, 0.95]]   # x0, y0, x1, y1 en fractions (0–1)
zone: [0.0, 0.18, 1.0, 0.80]    # seule zone envoyée (lignes de médicaments)
attendu:
  age: null
  poids: null
  lignes:
    - produit_id: 24914b95-166d-4232-9f4c-22cae90ddd21   # id dans la nomenclature (synapse-admin search), ou null
      marque: DOLIPRANE
      dosage: 1000MG
      forme: COMPRIME
      posologie: {dose_par_prise: 1, unite: cp, frequence: 3/j, duree: 5 j, voie: null}
    - produit_id: a510e119-db6e-4aa9-a78c-a0cb3a670f5d   # SMECTA FRAISE
      marque: SMECTA
      dosage: 3G/SACHET
      forme: null
      posologie: {dose_par_prise: 1, unite: sachet, frequence: 3/j, duree: null, voie: null}
      produits_acceptes: [6e868a35-622b-41af-a71a-d4f5302c3f71]   # SMECTA ORANGE-VANILLE, aussi juste
      incertain_accepte: true     # « Smecta » sans arôme : « incertain » est une bonne réponse
      lu: "Smecta 1 sach x3/j"    # la ligne telle que VOUS la lisez (mode --recherche)
    - ecrit_en: dci               # le médecin a écrit la DCI (nom commun) et non une marque
      marque: OMEPRAZOLE          # la DCI telle qu'écrite
      code_dci: 10 A 001          # groupe attendu : code DCI + dosage (+ forme si écrite), jamais une marque
      dosage: 20MG
      forme: GELULE
      lu: "Omeprazole 20 gél"
      posologie: {dose_par_prise: 1, unite: gélule, frequence: 1/j, duree: null, voie: null}
```

Les identifiants (`produit_id`) et codes DCI viennent de la nomenclature en cours : ils changent avec les mises à
jour mensuelles (`uv run python examples/make_examples.py` régénère les exemples fictifs avec les bons).

**Écrit en marque ou en DCI** (`ecrit_en`, défaut `marque`) : une ligne en marque attend le produit exact ; une ligne
en DCI attend le **groupe d'équivalents** (même `code_dci`, même dosage, même forme si elle est écrite), parmi lesquels
le pharmacien choisit le produit délivré.

**`lu`** : la ligne recopiée telle que vous la lisez sur l'ordonnance (nom, dosage, forme, comme écrits, fautes
comprises). Elle sert à mesurer la recherche seule, sans modèle (`--recherche`).

**Annoter seulement ce qui est écrit** : le banc juge la lecture, pas la connaissance du médecin.
Si l'ordonnance n'écrit pas la voie (« orale »), la durée ou la dose, mettez `null` ; un moteur qui les
devine est noté faux. Quand l'ordonnance ne permet pas de choisir entre plusieurs présentations (arôme,
conditionnement), listez-les dans `produits_acceptes` et mettez `incertain_accepte: true`.

`uv run python banc.py --apercu --data data` écrit, sans aucun appel, l'original et l'image envoyée côte à côte
(`results/<horodatage>/envoyees/`) : vérifiez chaque masque avant d'exécuter.

## Moteurs (options de `banc.py`)

| Moteur | Options |
| --- | --- |
| Claude (API Anthropic) | `--claude` (clé dans `ANTHROPIC_API_KEY`, jamais en option), `--claude-model claude-sonnet-5-5` pour comparer (défaut `claude-opus-5-5`) |
| Open-weight sur la machine GPU | `--local-model qwen3-vl:8b` (répétable), `--local-url http://localhost:11434/v1` (défaut, Ollama), `--no-structured` si le serveur refuse le JSON par schéma, `--think` pour réactiver le raisonnement |
| OCR local + structuration du texte | `--ocr-model deepseek-ocr --ocr-prompt "Free OCR." --structurer-model qwen3-coder:30b` |

Autres options : `--data data` (défaut `data/`, sinon les exemples fictifs), `--only ORD-001 ORD-004`,
`--diagnostic` (4 appels courts par moteur local avant la lecture), `--apercu`, `--nomenclature …`. Voir `--help`.

Serveurs sur la machine GPU (exemples, à adapter à la mémoire disponible) :

```bash
vllm serve Qwen/Qwen3-VL-32B-Instruct-FP8 --max-model-len 16384 --port 8000
ollama run qwen3-vl:8b        # alternative plus simple (base_url http://GPU:11434/v1)
```

Vérifiez la licence de chaque modèle pour un usage commercial avant de le retenir.

**Raisonnement (« thinking »)** : désactivé par défaut pour les moteurs locaux, en envoyant
`reasoning_effort: "none"` (accepté par Ollama et llama.cpp sur `/v1`). Il multiplie le temps de lecture
(plusieurs minutes par ordonnance) sans améliorer la transcription. Les balises `<think>…</think>` qu'un modèle
laisserait dans sa réponse sont retirées avant la lecture du JSON. Pour comparer, relancez avec
`--think`. Si un serveur refuse ce champ (erreur 400), le banc réessaie sans lui.

## Lancer

```bash
cd bench
read -s ANTHROPIC_API_KEY && export ANTHROPIC_API_KEY     # la clé reste dans ce terminal
uv run python banc.py --claude                            # ordonnances fictives d'abord
uv run python banc.py --claude --data data                # puis les vraies, masquées
uv run python banc.py --local-model qwen3-vl:8b --diagnostic --data data
```

Le script affiche dans le terminal : les échecs de lecture, la synthèse par moteur et par type face aux cibles
du cahier des charges, le détail ligne par ligne et le temps par ordonnance. Il écrit aussi
`results/<horodatage>/` (ignoré par git) : `rapport.html` (tableaux colorés, graphique, images envoyées),
`synthese.csv`, `lignes.csv`, `ordonnances.csv`, et la trace complète `details.json` / `run-*.jsonl`.

## Recherche seule, sans modèle

```bash
uv run python banc.py --recherche --data data
```

Aucune image n'est lue, aucun modèle n'est appelé : chaque ligne `lu` passe par la reconnaissance de Synapse
(`synapse_admin.lecture`, la même que dans l'app). Le banc affiche, par type d'ordonnance et par écriture (marque /
DCI) : le **rappel** (la bonne réponse figure parmi les propositions ; objectif ≈ 98 %, car un modèle ne pourra jamais
choisir un produit absent), puis la part identifiée juste, à confirmer, absente, et **identifiée fausse (cible 0)**,
avec la liste des lignes à revoir. CSV dans `results/<horodatage>/`.

## Ce que mesure le banc

- **exact** : le produit choisi est celui attendu (identifiant de la nomenclature).
- **incertain** : le moteur a répondu « incertain », a cité un produit hors de la liste, ou a manqué la ligne.
- **erreur** : mauvais produit choisi avec assurance — le pire cas, doit rester à 0.
- **posologie_ok** : dose par prise, unité, fréquence, durée et voie identiques après normalisation.
- **doses inventées** : une dose donnée là où l'ordonnance n'en écrit pas (ou sur une ligne inventée) — cible 0.
- Le choix du produit se fait toujours **parmi des propositions réelles** de la reconnaissance Synapse : une
  présentation pour une marque, un groupe d'équivalents pour une DCI (une DCI ne mène jamais à une marque choisie).
- **accord_regles** : le choix du modèle est aussi la première proposition des règles (sert à fixer la décision).

