# Déploiement de l'API Synapse sur le serveur (mahaya.ddns.me)

```
Téléphone ──HTTPS──▶ Nginx (443, mahaya.ddns.me/synapse/) ──▶ API (127.0.0.1:8100) ──▶ nomenclature + analyse VIDAL
```

- **systemd** garde l'API allumée : démarrage au boot, relance en cas d'erreur, journaux.
- **Nginx** expose l'API en HTTPS (certificat Let's Encrypt renouvelé par certbot) ; l'API elle-même n'écoute que
  sur 127.0.0.1. L'API est servie sous le préfixe `/synapse/` (le domaine accueille d'autres applications) :
  `https://mahaya.ddns.me/synapse/v1/…` → API `/v1/…`. Seul `/synapse/v1/` est transmis ; 10 requêtes/s par
  adresse au plus ; aucun journal d'accès pour Synapse.

Fichiers Nginx (`deploy/nginx/`) :

| Fichier | Installé dans | Rôle |
| --- | --- | --- |
| `mahaya-http.conf` | `sites-available/mahaya` (temporaire) | HTTP seul, le temps d'obtenir le premier certificat |
| `mahaya.conf` | `sites-available/mahaya` | domaine `mahaya.ddns.me` : HTTPS, redirection HTTP, inclut une ligne par application |
| `synapse.conf` | `snippets/synapse.conf` | `location /synapse/v1/` → API |
| `synapse-limites.conf` | `conf.d/synapse-limites.conf` | limite de débit (contexte http) |

Ajouter une autre application : créer `/etc/nginx/snippets/autre-appli.conf` avec ses `location /autre-appli/ { … }`,
décommenter la ligne `include` correspondante dans `mahaya.conf`, puis `sudo nginx -t && sudo systemctl reload nginx`.
- Le contenu VIDAL reste sur le serveur ; l'API ne reçoit que des identifiants de produits, rien n'est enregistré.
  Tout contenu VIDAL renvoyé à l'app (`/v1/produits/{id}/vidal`) porte sa citation « © VIDAL — fiche VMP n, révision
  du … » (licence : mot à mot ou résumé autorisés avec citation).

## 1. Code et dépendances

```bash
cd ~/Synapse && git pull && cd backend && uv sync && cd ..
```

## 2. Fichiers en vigueur (liens)

L'API lit trois fichiers par des liens stables ; après chaque publication mensuelle, on change les liens (l'API prend
en compte le nouveau fichier sans redémarrer).

```bash
mkdir -p ~/synapse-donnees
ln -sfn ~/Synapse/nomenclature/publications/nomenclature-2026-08.sqlite ~/synapse-donnees/nomenclature.sqlite
ln -sfn ~/Synapse/nomenclature/vidal/analyse-2026-08-vidal-261120101.sqlite ~/synapse-donnees/analyse.sqlite
ln -sfn ~/Synapse/nomenclature/vidal/fiches-vidal-261120101.sqlite ~/synapse-donnees/fiches.sqlite
ls -l ~/synapse-donnees
```

Les fiches VIDAL (`documents/html-vmp/vmp_<groupe>.html`, jamais dans git) sont transformées une fois par livraison
VIDAL :

```bash
uv run --project backend synapse-admin vidal fiches --vidal vidal_db/vidalmobile.db --dossier documents/html-vmp
```

### Recherche par le sens (BGE-M3 local, via Ollama)

Les questions du pharmacien (`POST /v1/question`) sont cherchées en plein texte **et** par le sens : un modèle
d'embedding multilingue (BGE-M3, comprend aussi l'arabe) tourne sur le serveur via Ollama ; ni les fiches ni les
questions ne quittent la machine. Calcul des vecteurs une fois par livraison (long : une à quelques heures sur
processeur ; peut être interrompu et relancé, il reprend où il s'est arrêté) :

```bash
ollama pull bge-m3
curl -s localhost:11434/api/embed -d '{"model":"bge-m3","input":["essai"]}' | head -c 80; echo
nohup uv run --project backend synapse-admin vidal vecteurs --fiches ~/synapse-donnees/fiches.sqlite > ~/vecteurs.log 2>&1 &
tail -f ~/vecteurs.log
```

Le seuil de similarité (`SYNAPSE_EMBEDDING_SEUIL`, défaut 0.5) se règle dans `api.env` après évaluation sur de
vraies questions.

### Sélection par Claude (facultative, désactivée par défaut)

Avec `SYNAPSE_LLM=claude`, Claude rédige une réponse courte à la question à partir des passages trouvés (texte
VIDAL) ; chaque phrase renvoie à ses extraits numérotés, qui ouvrent la fiche VIDAL au passage cité. Le serveur
vérifie chaque phrase contre les seuls passages qu'elle cite : tout nombre (dose, durée, seuil), tout terme de
gravité ou de conduite (contre-indiqué, déconseillé, précaution, surveiller…), toute négation d'une gravité et tout
nom en capitales doivent y figurer, et les formules rassurantes (« sans risque », « compatible »…) sont refusées.
Dans Axone, une phrase hors règle est renvoyée une fois à Claude avec le motif du refus pour être réécrite ; si
elle reste hors règle, elle seule est retirée et l'app le signale. Sans réponse vérifiée, l'app affiche les
références des rubriques VIDAL (jamais le texte des passages). Le journal (`journalctl -u synapse-api`) ne garde que
le motif des refus et des pannes (« terme absent des passages », « Claude indisponible »…), jamais la question. **Seuls la question et ces
passages partent chez Anthropic** (aucun identifiant, aucune ordonnance). Panne, délai (20 s) ou réponse invalide :
l'API renvoie les passages de la recherche, sans Claude. La clé reste sur le serveur (jamais dans l'app, git ou un
chat). Les requêtes activent le repli automatique côté serveur d'Anthropic (`fallbacks`) si le modèle est surchargé.

```bash
grep -q '^ANTHROPIC_API_KEY=' ~/.config/synapse/api.env || { read -rs K && echo "ANTHROPIC_API_KEY=$K" >> ~/.config/synapse/api.env; unset K; }
grep -q '^SYNAPSE_LLM=' ~/.config/synapse/api.env || echo "SYNAPSE_LLM=claude" >> ~/.config/synapse/api.env
chmod 600 ~/.config/synapse/api.env && sudo systemctl restart synapse-api
```

`read -rs` attend la clé sans rien afficher : la coller puis Entrée. Pour désactiver : `SYNAPSE_LLM=off` dans
`api.env`, puis redémarrer. Le modèle se change avec `SYNAPSE_LLM_MODELE` (défaut `claude-opus-5-5`).

### Conseils au patient (démonstration)

Les conseils sont rédigés **à l'avance**, par lots, par Claude à partir des fiches VIDAL (même clé
`ANTHROPIC_API_KEY`), vérifiés automatiquement, puis publiés avec le statut « à valider ». Au comptoir, l'API ne fait
que les lire. Seuls des passages VIDAL partent chez Anthropic. Commencer par 20 groupes pour mesurer durée et coût
(console Anthropic), puis lancer le reste en tâche de fond ; la commande reprend là où elle s'est arrêtée.

```bash
cd ~/Synapse && set -a && . ~/.config/synapse/api.env && set +a
uv run --project backend synapse-admin vidal conseils --fiches ~/synapse-donnees/fiches.sqlite --analyse ~/synapse-donnees/analyse.sqlite --limite 20
ln -sfn ~/Synapse/nomenclature/vidal/conseils-vidal-261120101.sqlite ~/synapse-donnees/conseils.sqlite
sudo cp deploy/synapse-api.service /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl restart synapse-api
nohup uv run --project backend synapse-admin vidal conseils --fiches ~/synapse-donnees/fiches.sqlite --analyse ~/synapse-donnees/analyse.sqlite > ~/conseils.log 2>&1 &
```

L'API sert aussi les conseils « à valider » (`SYNAPSE_CONSEILS_NON_VALIDES`, 1 par défaut) ; en version finale, mettre
`SYNAPSE_CONSEILS_NON_VALIDES=0` dans `api.env` pour ne servir que les conseils validés.

## 3. Clé d'accès (hors git)

```bash
mkdir -p ~/.config/synapse
python3 -c "import secrets; print(secrets.token_urlsafe(32))"      # copier la clé affichée
read -s CLE && echo "SYNAPSE_API_CLES=$CLE" > ~/.config/synapse/api.env && chmod 600 ~/.config/synapse/api.env
```

La même clé sera configurée dans l'app. Ne jamais la coller dans un chat, un ticket ou git. Plusieurs clés :
`SYNAPSE_API_CLES=cle1,cle2` (par exemple une par pharmacie pilote, pour pouvoir en révoquer une).

## 4. Service systemd

```bash
sudo cp deploy/synapse-api.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now synapse-api
systemctl status synapse-api --no-pager
curl -s localhost:8100/v1/sante                                      # → {"statut":"ok"}
```

Journaux : `journalctl -u synapse-api -f` · arrêt : `sudo systemctl stop synapse-api` ·
après un `git pull` qui change le code : `sudo systemctl restart synapse-api`.

## 4 bis. Mode réseau local (pilote, sans Internet)

Seulement si le serveur ne peut pas être joint depuis Internet. L'API est alors servie sur le Wi-Fi du serveur,
`http://192.168.100.33:8100`, sans HTTPS (clé en clair sur le Wi-Fi : réseau de confiance uniquement) :

```bash
echo "SYNAPSE_API_HOTE=0.0.0.0" >> ~/.config/synapse/api.env
sudo ufw allow from 192.168.100.0/24 to any port 8100 proto tcp
sudo systemctl restart synapse-api && sudo systemctl stop nginx
```

**Jamais de redirection du port 8100 sur la box** : la clé circulerait en clair sur Internet.

## 5. Nginx et certificat HTTPS

### 5.1 Repasser l'API derrière le proxy (si le mode 4 bis était actif)

```bash
sed -i '/^SYNAPSE_API_HOTE=/d' ~/.config/synapse/api.env
sudo ufw delete allow from 192.168.100.0/24 to any port 8100 proto tcp 2>/dev/null
sudo ufw delete allow 8100/tcp 2>/dev/null
sudo systemctl restart synapse-api
ss -ltn | grep 8100                                                  # doit montrer 127.0.0.1:8100, pas 0.0.0.0
```

### 5.2 Installation

```bash
sudo systemctl disable --now caddy 2>/dev/null                       # libère les ports 80/443 si Caddy était installé
sudo apt update && sudo apt install -y nginx certbot
sudo rm -f /etc/nginx/sites-enabled/default
sudo mkdir -p /var/www/certbot
```

### 5.3 Premier certificat (HTTP seul, le temps que Let's Encrypt vérifie le domaine)

Pré-requis : la box redirige **80 et 443** vers 192.168.100.33 et le pare-feu les ouvre (section 6).

```bash
sudo cp deploy/nginx/mahaya-http.conf /etc/nginx/sites-available/mahaya
sudo ln -sfn /etc/nginx/sites-available/mahaya /etc/nginx/sites-enabled/mahaya
sudo nginx -t && sudo systemctl reload nginx
sudo certbot certonly --webroot -w /var/www/certbot -d mahaya.ddns.me \
     --agree-tos --no-eff-email --register-unsafely-without-email
```

`--register-unsafely-without-email` : aucune adresse n'est confiée à Let's Encrypt (pas d'avis d'expiration ; le
renouvellement est automatique). Pour recevoir ces avis, remplacer par `-m <adresse>`.

### 5.4 Configuration HTTPS définitive

Si l'ancienne configuration (API à la racine, fichier `sites-available/synapse`) est en place, la retirer d'abord,
sinon `nginx -t` signale la zone « synapse » et le domaine en double :

```bash
sudo rm -f /etc/nginx/sites-enabled/synapse /etc/nginx/sites-available/synapse
```

Puis :

```bash
sudo cp deploy/nginx/synapse-limites.conf /etc/nginx/conf.d/
sudo cp deploy/nginx/synapse.conf /etc/nginx/snippets/synapse.conf
sudo cp deploy/nginx/mahaya.conf /etc/nginx/sites-available/mahaya
sudo ln -sfn /etc/nginx/sites-available/mahaya /etc/nginx/sites-enabled/mahaya
sudo nginx -t && sudo systemctl reload nginx
```

### 5.5 Renouvellement automatique

certbot installe un minuteur (deux essais par jour). Recharger Nginx après chaque renouvellement :

```bash
echo -e '#!/bin/sh\nsystemctl reload nginx' | sudo tee /etc/letsencrypt/renewal-hooks/deploy/nginx-reload.sh
sudo chmod +x /etc/letsencrypt/renewal-hooks/deploy/nginx-reload.sh
sudo certbot renew --dry-run                                         # doit finir par « Congratulations »
systemctl list-timers | grep certbot
```

## 6. Réseau

1. **DDNS** : `mahaya.ddns.me` doit pointer vers l'IP publique actuelle de la box
   (`dig +short mahaya.ddns.me` doit donner la même IP que `curl -s ifconfig.me`).
2. **Routeur** : rediriger les ports **80** et **443** (TCP) vers 192.168.100.33, et **supprimer la redirection
   8100**. Le port 80 ne sert qu'au certificat (et redirige vers HTTPS).
3. **Pare-feu** :
   ```bash
   sudo ufw allow 80/tcp && sudo ufw allow 443/tcp && sudo ufw status
   ```
4. Ne pas ouvrir 8100 (ni 8890, 3000, 11434) : seul Nginx est exposé.

## 7. Vérification depuis l'extérieur (téléphone en 4G, hors Wi-Fi de la maison)

```bash
curl -s https://mahaya.ddns.me/synapse/v1/sante                                       # {"statut":"ok"}
curl -s -o /dev/null -w "%{http_code}\n" https://mahaya.ddns.me/synapse/v1/version     # 401 sans clé
curl -s -o /dev/null -w "%{http_code}\n" https://mahaya.ddns.me/v1/sante               # 404 (plus à la racine)
```

Dans l'app : À propos → Serveur d'analyse → adresse `https://mahaya.ddns.me/synapse` (sans port), puis « Tester la
connexion ». Certificat : `sudo certbot certificates` (date d'expiration).

## Si ça ne marche pas

| Symptôme | Cause probable |
| --- | --- |
| `curl localhost:8100/v1/sante` échoue | `systemctl status synapse-api` : clé manquante, chemin des liens, `uv sync` non fait |
| certbot échoue (« Timeout during connect », « unauthorized ») | port 80 non redirigé ou bloqué par le fournisseur d'accès, DDNS pas à jour, pare-feu |
| `nginx -t` : « cannot load certificate » | mahaya.conf installé avant le certificat : revenir à 5.3 |
| `nginx` ne démarre pas : « Address already in use » | Caddy ou autre service sur 80/443 : `sudo ss -ltnp \| grep -E ':80 \|:443 '` |
| 502 Bad Gateway | Nginx marche, l'API est arrêtée : `sudo systemctl start synapse-api` |
| `/v1/produits/…/vidal` répond 503 | `SYNAPSE_FICHES` absent du service : recopier `synapse-api.service`, `daemon-reload`, redémarrer |
| `/v1/question` répond `"mode": "mots-clés"` | Ollama arrêté, `bge-m3` absent, ou vecteurs pas encore calculés |
| Le service refuse de démarrer : « SYNAPSE_LLM=claude sans ANTHROPIC_API_KEY » | clé absente de `api.env` (voir Sélection par Claude) |
| `/v1/question` répond `"selection": "recherche"` avec `SYNAPSE_LLM=claude` | clé invalide, crédit épuisé, Internet coupé ou délai de 20 s dépassé : `journalctl -u synapse-api` |
| 429 Too Many Requests | limite de 10 requêtes/s atteinte (normal en rafale) |
| L'app : « serveur injoignable » avec `http://…:8100` | l'app n'accepte le HTTP que vers 192.168.100.33 : utiliser `https://mahaya.ddns.me/synapse` |
| L'app refuse l'adresse `https://mahaya.ddns.me/synapse` | APK antérieure au préfixe : installer la nouvelle APK |
| `nginx -t` : « zero size shared memory zone "synapse" » | `conf.d/synapse-limites.conf` absent (5.4) |
| Fonctionne en Wi-Fi local mais pas en 4G | redirection du routeur ou IP publique partagée (CGNAT) : voir avec le fournisseur d'accès |

## Après chaque nouvelle publication

```bash
uv run --project backend synapse-admin vidal publier --vidal vidal_db/vidalmobile.db
ln -sfn ~/Synapse/nomenclature/publications/nomenclature-AAAA-MM.sqlite ~/synapse-donnees/nomenclature.sqlite
ln -sfn ~/Synapse/nomenclature/vidal/analyse-AAAA-MM-vidal-LIVRAISON.sqlite ~/synapse-donnees/analyse.sqlite
```

Nouvelle livraison VIDAL (fiches HTML mises à jour) :

```bash
uv run --project backend synapse-admin vidal fiches --vidal vidal_db/vidalmobile.db --dossier documents/html-vmp
ln -sfn ~/Synapse/nomenclature/vidal/fiches-vidal-LIVRAISON.sqlite ~/synapse-donnees/fiches.sqlite
uv run --project backend synapse-admin vidal vecteurs --fiches ~/synapse-donnees/fiches.sqlite
```
