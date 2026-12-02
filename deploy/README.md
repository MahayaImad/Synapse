# Déploiement de l'API Synapse sur le serveur (mahaya.ddns.me)

```
Téléphone ──HTTPS──▶ Caddy (443, certificat Let's Encrypt) ──▶ API (127.0.0.1:8100) ──▶ nomenclature + analyse VIDAL
```

- **systemd** garde l'API allumée : démarrage au boot, relance en cas d'erreur, journaux.
- **Caddy** expose l'API en HTTPS (certificat automatique) ; l'API elle-même n'écoute que sur 127.0.0.1.
- Le contenu VIDAL ne quitte pas le serveur ; l'API ne reçoit que des identifiants de produits, rien n'est enregistré.

## 1. Code et dépendances

```bash
cd ~/Synapse && git pull && cd backend && uv sync && cd ..
```

## 2. Fichiers en vigueur (liens)

L'API lit deux fichiers par des liens stables ; après chaque publication mensuelle, on change les liens (l'API prend
en compte le nouveau fichier sans redémarrer).

```bash
mkdir -p ~/synapse-donnees
ln -sfn ~/Synapse/nomenclature/publications/nomenclature-2026-08.sqlite ~/synapse-donnees/nomenclature.sqlite
ln -sfn ~/Synapse/nomenclature/vidal/analyse-2026-08-vidal-261120101.sqlite ~/synapse-donnees/analyse.sqlite
ls -l ~/synapse-donnees
```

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

Tant que le serveur n'est pas joignable depuis Internet (ports entrants bloqués par le fournisseur d'accès ou IP
partagée), l'API est servie **sur le réseau local seulement** : téléphones et PC sur le même Wi-Fi que le serveur,
adresse `http://192.168.100.33:8100`. Sans HTTPS : la clé circule en clair sur le Wi-Fi local, à n'utiliser que sur
un réseau de confiance (pas de Wi-Fi public). Aucune redirection de port sur la box.

```bash
echo "SYNAPSE_API_HOTE=0.0.0.0" >> ~/.config/synapse/api.env
sudo ufw delete allow 8100/tcp 2>/dev/null; sudo ufw allow from 192.168.100.0/24 to any port 8100 proto tcp
sudo systemctl restart synapse-api && sudo systemctl stop caddy && sudo systemctl disable caddy
curl -s http://192.168.100.33:8100/v1/sante                          # depuis le serveur ou un PC du réseau
```

Supprimer aussi, dans la box, toute redirection des ports 8100, 80 et 443. Retour au mode Internet (Caddy) :
retirer la ligne `SYNAPSE_API_HOTE` d'`api.env`, `sudo ufw delete allow from 192.168.100.0/24 to any port 8100 proto tcp`,
`sudo systemctl restart synapse-api && sudo systemctl enable --now caddy`.

## 5. Caddy

Installation (dépôt officiel, voir https://caddyserver.com/docs/install) :

```bash
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https curl
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo chmod o+r /usr/share/keyrings/caddy-stable-archive-keyring.gpg /etc/apt/sources.list.d/caddy-stable.list
sudo apt update && sudo apt install -y caddy
```

Configuration :

```bash
caddy validate --config deploy/Caddyfile --adapter caddyfile         # sans sudo ; doit finir par « Valid configuration »
sudo cp deploy/Caddyfile /etc/caddy/Caddyfile
sudo systemctl reload caddy
```

## 6. Réseau

1. **DDNS** : `mahaya.ddns.me` doit pointer vers l'IP publique actuelle de la box
   (`dig +short mahaya.ddns.me` doit donner la même IP que `curl -s ifconfig.me`).
2. **Routeur** : rediriger les ports **80** et **443** (TCP) vers l'adresse locale du serveur.
   Le port 80 sert uniquement à Caddy pour obtenir et renouveler le certificat.
3. **Pare-feu** :
   ```bash
   sudo ufw allow 80/tcp && sudo ufw allow 443/tcp && sudo ufw status
   ```
4. Ne pas ouvrir 8100 (ni 8890, 3000, 11434) : seul Caddy est exposé.

## 7. Vérification depuis l'extérieur (téléphone en 4G, hors Wi-Fi de la maison)

```bash
curl -s https://mahaya.ddns.me/v1/sante                                       # {"statut":"ok"}
curl -s -o /dev/null -w "%{http_code}\n" https://mahaya.ddns.me/v1/version     # 401 sans clé
curl -s -H "X-Cle-API: …" https://mahaya.ddns.me/v1/version                    # versions
```

Certificat : `journalctl -u caddy --no-pager | grep -i certificate`.

## Si ça ne marche pas

| Symptôme | Cause probable |
| --- | --- |
| `curl localhost:8100/v1/sante` échoue | `systemctl status synapse-api` : clé manquante, chemin des liens, `uv sync` non fait |
| Caddy ne trouve pas de certificat | ports 80/443 non redirigés, DDNS pas à jour, ou fournisseur d'accès qui bloque le port 80 |
| 502 Bad Gateway | Caddy marche, l'API est arrêtée : `sudo systemctl start synapse-api` |
| Fonctionne en Wi-Fi local mais pas en 4G | redirection du routeur ou IP publique partagée (CGNAT) : voir avec le fournisseur d'accès |

## Après chaque nouvelle publication

```bash
uv run --project backend synapse-admin vidal publier --vidal vidal_db/vidalmobile.db
ln -sfn ~/Synapse/nomenclature/publications/nomenclature-AAAA-MM.sqlite ~/synapse-donnees/nomenclature.sqlite
ln -sfn ~/Synapse/nomenclature/vidal/analyse-AAAA-MM-vidal-LIVRAISON.sqlite ~/synapse-donnees/analyse.sqlite
```
