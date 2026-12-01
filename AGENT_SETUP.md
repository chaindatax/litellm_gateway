# Instructions pour un agent : installation et configuration de la passerelle

Ce fichier s'adresse à un agent de code (Claude Code, Codex, OpenCode, Copilot CLI…) chargé d'installer cette
passerelle LiteLLM → GitHub Copilot sur le poste de l'utilisateur, puis de configurer ses outils. La référence
humaine est le [README](README.md) ; ce fichier en donne l'ordre d'exécution, les points de contrôle et les limites.

Toutes les commandes se lancent **depuis la racine de ce dépôt**.

## Objectif et critères de réussite

L'installation est terminée quand :

1. `./litellm-gateway status` indique que LiteLLM et Postgres tournent ;
2. `./litellm-setup status` montre le credential, la connexion GitHub (`GitHub connected as <login>`), la clé
   virtuelle et les modèles de `models.conf` ;
3. `./scripts/05-test.sh` répond correctement pour chaque modèle ;
4. chaque outil choisi par l'utilisateur (section 2 du README) appelle la passerelle avec succès.

## Règles à respecter

- **Ne jamais régénérer, modifier ni écraser `.env`** s'il existe : `LITELLM_SALT_KEY` chiffre les credentials en
  base, la changer les rend illisibles. Ne jamais supprimer le volume Postgres.
- **Ne jamais lancer `./litellm-gateway uninstall`** ni `docker compose down -v`.
- **Ne jamais afficher de secret** dans la sortie ou dans un message : master key, salt key, mot de passe Postgres,
  clé virtuelle (`sk-…`). Lire les secrets dans une variable (`MK=$(grep ^LITELLM_MASTER_KEY= .env | cut -d= -f2-)`)
  sans les `echo`.
- **Ne jamais committer** `.env`, `litellm-setup.conf`, `litellm-gateway` ni le fichier de clé (ils sont dans
  `.gitignore` ; ne pas forcer).
- **Demander avant de modifier un fichier de configuration d'outil existant** (`~/.config/opencode/…`, `~/.codex/…`,
  `~/.claude/…`, `~/.zshrc`). Créer un fichier séparé quand le README le prévoit (profil Codex, settings Claude
  Code) plutôt que modifier la configuration principale.
- Les scripts sont idempotents : en cas de doute, relancer plutôt que bricoler à la main.
- Ne pas cliquer sur « Test connection » dans l'UI LiteLLM : il ignore le credential `per_user_oauth` et vise
  github.com.

## Étape 0 — Informations à demander à l'utilisateur

Demander en une seule fois (proposer les valeurs par défaut) :

| Information | Variable | Défaut |
|---|---|---|
| Host GitHub de la licence Copilot | `GHE_HOST` | `<tenant>.ghe.com`, ou `github.com` |
| Nom du credential (immuable, sans espace) | `CREDENTIAL_NAME` | `ghe-copilot` |
| Fichier de la clé virtuelle | `KEY_FILE` | `$HOME/.config/litellm/copilot.key` |
| Outils à configurer | — | ceux détectés par `which opencode codex claude copilot` |
| Modèles à déclarer | `models.conf` | la liste versionnée, à ajuster après `./litellm-setup available` |

## Étape 1 — Prérequis et état existant

```sh
docker compose version || podman compose version   # moteur de conteneurs + Compose v2
command -v curl python3 openssl
ls -la .env litellm-setup.conf litellm-gateway 2>/dev/null   # installation déjà présente ?
```

- Pas de moteur de conteneurs : s'arrêter et demander à l'utilisateur d'installer Docker Desktop, Podman ou
  Rancher Desktop (ne pas l'installer sans accord).
- `.env` présent : la passerelle est déjà installée. Passer à l'étape 2 en vérifiant seulement qu'elle tourne
  (`./litellm-gateway status`, sinon `./litellm-gateway up`).

## Étape 2 — Installer et démarrer la passerelle

Uniquement si `.env` n'existe pas :

```sh
LITELLM_DIR="$PWD" sh quickstart.sh
```

`LITELLM_DIR` est indispensable : sans lui, le script installe ailleurs (`~/litellm-gateway`). Le script ne pose
aucune question quand il tourne sous un agent ; il crée `.env` (droits 600), le lanceur `./litellm-gateway` et démarre
LiteLLM + Postgres.

Contrôles :

```sh
./litellm-gateway status
PORT=$(grep ^LITELLM_PORT= .env | cut -d= -f2-); echo "port: $PORT"
curl -fsS "http://127.0.0.1:$PORT/health/liveliness"
```

Si le port n'est pas `4000`, il faudra `LITELLM_URL=http://127.0.0.1:<port>` dans `litellm-setup.conf` et adapter
toutes les URL des outils à l'étape 5.

## Étape 3 — Réglages du poste

```sh
[ -f litellm-setup.conf ] || cp litellm-setup.conf.example litellm-setup.conf
```

Puis renseigner dans `litellm-setup.conf` les valeurs de l'étape 0 : `GHE_HOST`, `CREDENTIAL_NAME`, `KEY_FILE`, et
`LITELLM_URL` si le port diffère. Laisser `LITELLM_USER=default_user_id` sauf demande contraire.

## Étape 4 — Configurer LiteLLM

Lancer **un script par étape**, dans l'ordre, et vérifier la sortie de chacun avant de passer au suivant. Ne pas
lancer `./litellm-setup` (tout-en-un) : la connexion GitHub bloque en attendant une action humaine. Les scripts trouvent
seuls l'installation (ce dossier, `~/litellm-gateway`, `LITELLM_DIR` ou le conteneur en cours d'exécution) : ne rien
copier ni déplacer.

```sh
./scripts/01-credential.sh
./scripts/02-key.sh          # écrit la clé virtuelle dans KEY_FILE (ne pas l'afficher)
```

Si un script échoue, lire son message d'erreur, le signaler à l'utilisateur et s'arrêter : ne pas tenter de
contournement (appels `curl` manuels, modification des scripts, réinstallation).

### 4.1 Connexion GitHub (action humaine requise)

`./scripts/03-connect.sh` affiche une URL (`https://<GHE_HOST>/login/device`) et un code, puis attend que
l'utilisateur valide dans son navigateur. Il n'y a pas de délai d'expiration côté script.

1. Lancer `./scripts/03-connect.sh` **en arrière-plan** (ou avec un délai d'attente long), en capturant la sortie.
2. Transmettre immédiatement à l'utilisateur l'URL et le code (le code n'est pas un secret durable ; il est aussi
   copié dans le presse-papiers sur macOS) et lui demander de valider.
3. Attendre la fin de la commande : `connected as <login>` = succès.
   - `no_copilot_seat` : le compte n'a pas de licence Copilot sur ce host. S'arrêter et le signaler.
   - autre statut (code expiré, refus) : relancer `./scripts/03-connect.sh`.

Si la connexion existe déjà, la commande affiche `already connected as <login>` et rend la main.

### 4.2 Modèles

```sh
./litellm-setup available    # modèles offerts par la licence (peut échouer après une mise à jour LiteLLM)
```

Comparer avec `models.conf`. Si un modèle de `models.conf` n'est pas offert, ou si l'utilisateur en veut d'autres,
proposer la modification de `models.conf` (format : `<id-copilot> [drop_params]` ; `drop_params` pour Gemini) et
attendre son accord avant de l'éditer, car le fichier est versionné et partagé entre postes.

```sh
./scripts/04-models.sh
./scripts/05-test.sh
./litellm-setup status
```

Si un test échoue, consulter le tableau de dépannage (section 3 du README) avant toute autre action. Rappels :
GPT/Codex/Grok ne marchent que via `/v1/responses` ; Gemini a besoin de `drop_params` et d'un `max_tokens` suffisant.

## Étape 5 — Configurer les outils

Uniquement pour les outils installés **et** choisis par l'utilisateur. Suivre la section correspondante du README en
remplaçant `/Users/<you>` par le vrai `$HOME` et le port si besoin :

| Outil | Section | Fichier à créer | Vérification |
|---|---|---|---|
| OpenCode ≥ 2.x | 2.1 | `~/.config/opencode/opencode.jsonc` (fusionner avec l'existant, avec accord) | `opencode models \| grep litellm` |
| Codex ≥ 0.17x | 2.2 | `~/.codex/litellm.config.toml` (ne pas toucher `config.toml`) ; garder `features.apps = false` | `codex --profile litellm exec "Reply OK"` |
| Claude Code | 2.3 | `~/.claude/litellm.settings.json` | `claude --settings ~/.claude/litellm.settings.json -p "Reply OK"` |
| Copilot CLI ≥ 1.0 | 2.4 | aucun : script `./copilot-litellm` (lien dans `~/.local/bin` si l'utilisateur le souhaite) | `./copilot-litellm claude-sonnet-5.5 -p "Reply OK"` |
| Claude Desktop | 2.5 | aucun : configuration dans l'app | donner les étapes à l'utilisateur, l'agent ne peut pas les faire |

Dans les configurations, ne lister que des modèles réellement déclarés dans la passerelle (`./litellm-setup status`).
Le fichier de clé est référencé par son chemin (`{file:…}`, `cat <chemin absolu>`), jamais copié en clair dans une
configuration.

## Étape 6 — Compte rendu à l'utilisateur

Terminer par un résumé court :

- URL de la passerelle et de l'UI (`http://127.0.0.1:<port>/ui`, utilisateur `admin`, mot de passe =
  `LITELLM_MASTER_KEY` de `.env` — indiquer où le trouver, ne pas l'afficher) ;
- login GitHub connecté et host ;
- modèles déclarés et résultat de `./scripts/05-test.sh` (succès / échecs avec l'erreur) ;
- outils configurés, fichiers créés ou modifiés, et commande de lancement de chacun ;
- étapes laissées à l'utilisateur (Claude Desktop, alias shell, modèles à retirer dans l'UI…).

## Cas particuliers

| Situation | Conduite à tenir |
|---|---|
| Connexion GitHub expirée plus tard (`Connect GitHub Copilot for credential …`) | `./scripts/03-connect.sh`, puis étape 4.1 |
| Nouveau modèle à ajouter | l'ajouter à `models.conf`, `./scripts/04-models.sh`, `./scripts/05-test.sh`, puis l'ajouter dans les configurations d'outils |
| Modèle à retirer ou option à changer sur un modèle existant | le script ne modifie rien d'existant : supprimer le modèle dans l'UI, puis `./scripts/04-models.sh` |
| Répliquer la liste de modèles d'un autre poste | `./litellm-setup export` sur la source, committer `models.conf` (avec accord) |
| Mise à jour de LiteLLM | `./litellm-gateway update`, puis `./litellm-setup status` et `./scripts/05-test.sh` |
| Credentials illisibles après réinstallation | `.env` a été régénéré : restaurer l'ancien, ne rien recréer |
