# Conception — API Synapse (recherche et analyse des interactions)

Date : 2026-12-02 · Statut : demandé le 2026-12-02 (« passe à l'API ») · Phase 2, sous-projet 2.
Prérequis : publication de la nomenclature (SQLite) et fichier d'analyse VIDAL (`synapse-admin vidal publier`).

## 1. Intention

L'app (et plus tard le back-office) envoie une liste de produits et reçoit les alertes d'interaction sourcées.
L'API tourne sur le serveur en Algérie ; le contenu VIDAL ne quitte jamais ce serveur (licence de recherche).

## 2. Points d'accès (`/v1`, JSON, français)

| Méthode | Chemin | Rôle |
| --- | --- | --- |
| GET | `/v1/sante` | `{"statut": "ok"}` — sans clé, pour la supervision |
| GET | `/v1/version` | version de la nomenclature, de VIDAL (date, livraison), date de publication |
| GET | `/v1/produits?q=…&limite=20` | recherche (même moteur que `synapse-admin search`) |
| GET | `/v1/produits/{id}` | fiche courte + couverture VIDAL (complète / partielle / aucune) et statut de liaison |
| POST | `/v1/analyse` | `{"produits": [id, …]}` (2 à 30) → alertes, non vérifiables, inconnus, source, avertissement |

Chaque alerte : produits (id, marque), `gravite` (code VIDAL) et `libelle`, `risque`, `conduite`, `classes`,
`liaison_a_verifier`, `source`. Réponse toujours accompagnée de « Outil d'aide : la décision reste au pharmacien ».

## 3. Sécurité et données

- Clé d'accès dans l'en-tête `X-Cle-API`, comparée en temps constant ; clés dans `SYNAPSE_API_CLES` (séparées par
  des virgules). Sans clé configurée, l'API refuse de démarrer (sauf `SYNAPSE_API_SANS_CLE=1`, développement).
- Aucune donnée patient : l'API ne reçoit que des identifiants de produits ; rien n'est enregistré (pas de journal
  du contenu des requêtes).
- Écoute sur `127.0.0.1` ; exposition par un proxy HTTPS (Caddy ou Nginx) sur le serveur — jalon déploiement.

## 4. Configuration

`SYNAPSE_NOMENCLATURE` (publication SQLite), `SYNAPSE_ANALYSE` (fichier d'analyse). Fichiers ouverts en lecture
seule à chaque requête (un remplacement atomique par une nouvelle publication est pris en compte sans redémarrage).

## 5. Architecture

`backend/src/synapse_api/` : `app.py` (`creer_app(config)`, routes), `config.py` (lecture de l'environnement),
`modeles.py` (schémas Pydantic). Réutilise `synapse_admin.search` et `synapse_admin.vidal_analyse.analyser`.
Lancement : `uv run --project backend uvicorn synapse_api.app:app --host 127.0.0.1 --port 8100`.

## 6. Vérification

Tests `TestClient` sur la mini-base VIDAL factice et une nomenclature de test : clé absente / fausse (401),
recherche, fiche, analyse (alerte, non vérifiable, inconnu), limites (1 produit, > 30 → 422), version, santé.

## 7. Hors périmètre

Écran d'analyse dans l'app, déploiement HTTPS, comptes utilisateurs, quotas, lecture d'ordonnance par l'API.
