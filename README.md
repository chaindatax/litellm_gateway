# Passerelle LiteLLM → GitHub Copilot Enterprise

Passerelle LiteLLM locale qui expose les modèles **GitHub Copilot** auxquels votre compte a droit
(GitHub.com ou tenant **GHE.com** à résidence des données, `<tenant>.ghe.com`) à n'importe quel outil de code
local : OpenCode, Codex, Claude Code, Copilot CLI, Claude Desktop, ou tout client compatible OpenAI ou Anthropic.

```
OpenCode / Codex / Claude Code / … ──► http://127.0.0.1:4000  (LiteLLM, Docker)
                                            │  credential GitHub Copilot (per_user_oauth)
                                            ▼
                    https://copilot-api.<tenant>.ghe.com   (ou api.githubcopilot.com)
```

Dans les exemples ci-dessous, remplacez :

| Placeholder | Signification | Exemple |
|---|---|---|
| `<tenant>.ghe.com` | Host GitHub Enterprise (GHE.com) | `acme.ghe.com` (ou `github.com`) |
| `<credential>` | Nom du credential dans LiteLLM | `ghe-copilot` |
| `<key-file>` | Fichier contenant la clé virtuelle LiteLLM | `~/.config/litellm/copilot.key` |

Versions validées : LiteLLM `latest` (déc. 2026), OpenCode 2.4, Codex 0.172, Claude Code 2.1, Copilot CLI 1.0.

---

## 0. Installation par scripts (recommandé)

Prérequis : Docker Desktop, Podman ou Rancher Desktop (avec Compose v2), `curl`, `python3`.

```sh
git clone git@github.com:chaindatax/litellm_gateway.git && cd litellm_gateway
```

**1. Démarrer la passerelle** (à sauter si LiteLLM est déjà installé, par exemple dans `~/litellm-gateway`) :

```sh
LITELLM_DIR="$PWD" sh quickstart.sh
```

Le script crée `.env` (clés aléatoires) et le lanceur `./litellm-gateway`, puis démarre LiteLLM + Postgres
(détails en 1.0).

**2. Renseigner les réglages du poste** :

```sh
cp litellm-setup.conf.example litellm-setup.conf
$EDITOR litellm-setup.conf        # GHE_HOST (<tenant>.ghe.com ou github.com), CREDENTIAL_NAME, KEY_FILE
```

**3. Créer l'authentification** :

```sh
./scripts/01-auth.sh
```

Ce script :

- crée le credential GitHub Copilot (`per_user_oauth` sur `GHE_HOST`) ;
- crée la clé virtuelle des outils et l'écrit dans `KEY_FILE`, avec les droits 600 ;
- lance la connexion GitHub. Il affiche une URL (`https://<tenant>.ghe.com/login/device`) et un code, et ouvre le
  navigateur. Saisissez le code et validez : le script attend la validation puis affiche `connected as <login>`.

**4. Ajouter les modèles** :

```sh
./scripts/02-models.sh
```

Ce script déclare les modèles listés dans `models.conf`, puis appelle chacun d'eux avec la clé virtuelle. Pour ajouter
un modèle plus tard, ajoutez une ligne à `models.conf` et relancez le script.

**5. Configurer les outils installés** : section 2 (OpenCode, Codex, Claude Code, Copilot CLI, Claude Desktop).

Les deux scripts ne refont pas ce qui existe déjà et peuvent être relancés sans risque, par exemple quand la connexion
GitHub a expiré. Ils ne suppriment ni ne modifient rien d'existant : un modèle retiré de `models.conf` reste déclaré
(le supprimer dans l'UI).

### 0.1 Où les scripts trouvent la passerelle

Les scripts fonctionnent quel que soit le dossier d'installation de LiteLLM. Ils cherchent dans cet ordre :

1. `LITELLM_DIR` (variable d'environnement ou `litellm-setup.conf`) ;
2. ce dossier ;
3. `~/litellm-gateway` (dossier par défaut du quickstart officiel), puis `./litellm-gateway` ;
4. le dossier enregistré sur le conteneur LiteLLM en cours d'exécution.

La master key et le port sont lus sur le conteneur s'il tourne, sinon dans le `.env` de l'installation. Si plusieurs
passerelles tournent, précisez `LITELLM_DIR=<dossier>`.

### 0.2 Autres commandes

```sh
./litellm-setup status       # credential, connexion GitHub, clé, modèles déclarés
./litellm-setup available    # modèles Copilot offerts par la licence (id, éditeur, API supportées)
./litellm-setup export       # réécrit models.conf depuis la passerelle (pour la répliquer ailleurs)
./litellm-setup help         # étapes une par une : credential, key, connect, models, test
```

Format de `models.conf` : une ligne par modèle, `<id-copilot> [drop_params]`. Le nom dans LiteLLM est l'id Copilot ;
`<nom>=<id-copilot>` déclare un alias (ex. `claude-copilot=claude-sonnet-5.5`).
La commande `available` s'appuie sur des fonctions internes de LiteLLM et peut cesser de marcher après une mise à jour.

Contenu du dossier :

| Fichier | Rôle |
|---|---|
| `docker-compose.quickstart.yml`, `quickstart.sh`, `litellm-gateway` | La passerelle (LiteLLM + Postgres) |
| `scripts/01-auth.sh` | Étape 1 : credential, clé virtuelle, connexion GitHub |
| `scripts/02-models.sh` | Étape 2 : déclaration et test des modèles de `models.conf` |
| `litellm-setup`, `scripts/lib/common.sh` | Commandes complémentaires et code commun aux scripts |
| `litellm-setup.conf.example` | Modèle des réglages propres au poste → copier en `litellm-setup.conf` |
| `models.conf` | Liste des modèles à déclarer (versionnée, partagée entre postes) |
| `copilot-litellm` | Lanceur Copilot CLI via la passerelle (2.4) |

Les fichiers `.env`, `litellm-setup.conf` et `litellm-gateway` sont propres à chaque poste et ne sont pas versionnés.

---

## 1. Installation manuelle

Cette procédure fait la même chose que les scripts, à la main : démarrer la passerelle, puis la configurer par l'API
(sections 1.1 à 1.4) ou entièrement dans l'interface web (section 1.6).

### 1.0 Démarrer la passerelle

```sh
LITELLM_DIR="$PWD" sh quickstart.sh   # crée .env (clés aléatoires), le lanceur ./litellm-gateway, démarre LiteLLM + Postgres
./litellm-gateway                     # menu
./litellm-gateway up|down|restart|status|logs|open|update
```

- `LITELLM_DIR` est indispensable : sans `.env`, le script ne reconnaît pas ce dossier et installe ailleurs
  (`~/litellm-gateway`).
- URL : http://127.0.0.1:4000, avec l'interface sur `/ui` (utilisateur `admin`, mot de passe = `LITELLM_MASTER_KEY`
  de `.env`). Si le port 4000 est pris, le script prend le suivant libre : voir `LITELLM_PORT` dans `.env`.
- `.env` contient la master key, la salt key et le mot de passe Postgres. **Ne régénérez jamais `LITELLM_SALT_KEY`** :
  les credentials déjà chiffrés en base deviendraient illisibles.
- Les modèles et credentials sont stockés en base Postgres (`STORE_MODEL_IN_DB=True`).
- `./litellm-gateway stop` conserve modèles, clés et logs ; `./litellm-gateway uninstall` ⚠️ supprime la base et `.env`.

### 1.1 Créer le credential GitHub Copilot

UI → **LLM Credentials** → *Add*, provider **GitHub Copilot** :

| Champ | Valeur |
|---|---|
| `github_copilot_host` | `<tenant>.ghe.com` (ou `github.com`) |
| `github_copilot_auth_type` | `per_user_oauth` |

- **Pas de variables d'environnement à ajouter pour GHE.com** : le host suffit. LiteLLM en déduit
  `https://<tenant>.ghe.com/login/device`, `api.<tenant>.ghe.com` et `copilot-api.<tenant>.ghe.com`.
  Les variables `GITHUB_COPILOT_*` de la doc concernent l'ancien mode global, qui cible github.com en dur.
  Seule exception : définir `GITHUB_COPILOT_CLIENT_ID` si l'entreprise bloque l'application OAuth par défaut.
- **Le nom du credential est immuable.** Choisissez un nom sans espace (`ghe-copilot`). Sinon il faut l'encoder dans
  les URLs (`github%20copilot`), et le renommer obligera à recréer le credential et à refaire la connexion.

### 1.2 Connecter son compte GitHub (une fois par utilisateur)

En mode `per_user_oauth`, chaque utilisateur LiteLLM autorise son propre compte GitHub :
UI → *LLM Credentials* → `<credential>` → **Connect**, puis saisir le code affiché sur
`https://<tenant>.ghe.com/login/device`.

Vérification :

```sh
MK=$(grep ^LITELLM_MASTER_KEY= .env | cut -d= -f2-)
curl -s -H "Authorization: Bearer $MK" http://127.0.0.1:4000/credentials/user_connections
# → "connected": true, "github_login": "<votre login>"
```

Si un appel répond « Connect GitHub Copilot for credential … », la connexion a expiré ou été révoquée : refaites **Connect**.

### 1.3 Créer une clé virtuelle pour les outils

Les appels doivent utiliser une **clé virtuelle rattachée à l'utilisateur**, pas la master key, car c'est cette clé
qui permet à LiteLLM de retrouver la connexion GitHub de l'utilisateur.

```sh
mkdir -p ~/.config/litellm && umask 077
curl -s -X POST http://127.0.0.1:4000/key/generate -H "Authorization: Bearer $MK" \
  -H 'Content-Type: application/json' -d '{"user_id":"default_user_id","key_alias":"harnesses"}' \
  | python3 -c 'import json,sys;print(json.load(sys.stdin)["key"],end="")' > ~/.config/litellm/copilot.key
```

`default_user_id` est l'utilisateur admin créé par le quickstart. Adaptez-le si vous gérez plusieurs utilisateurs.
Le même `<key-file>` sert ensuite à tous les outils.

### 1.4 Déclarer les modèles

Les modèles disponibles dépendent de la licence Copilot (Claude, GPT, Gemini, Grok…). Le **menu de choix de modèle
de Copilot dans l'IDE** donne les identifiants. Pour en déclarer un :

```sh
curl -s -X POST http://127.0.0.1:4000/model/new -H "Authorization: Bearer $MK" -H 'Content-Type: application/json' \
  -d '{"model_name":"claude-sonnet-5.5","litellm_params":{"model":"github_copilot/claude-sonnet-5.5","litellm_credential_name":"<credential>"}}'
```

> ⚠️ À l'ajout d'un modèle dans l'UI, le bouton **« Test connection » ne fonctionne pas** avec un credential
> `per_user_oauth` : il passe par l'authentificateur par défaut, qui cible github.com. Enregistrez sans tester,
> puis testez avec `curl` et la clé virtuelle :

```sh
KEY=$(cat ~/.config/litellm/copilot.key)
curl -s http://127.0.0.1:4000/v1/chat/completions -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model":"claude-sonnet-5.5","messages":[{"role":"user","content":"Reply OK"}]}'
```

### 1.5 Quelle API pour quelle famille de modèles

Copilot n'expose pas tous les modèles sur toutes les API. Voici ce qui fonctionne via LiteLLM :

| Famille | `/v1/chat/completions` | `/v1/messages` (Anthropic) | `/v1/responses` |
|---|---|---|---|
| Claude | ✅ | ✅ | ✅ |
| Gemini, Kimi… | ✅ | – | ✅ |
| GPT-5.x / 6.x, Codex, Grok | ❌ ¹ | – | ✅ |

¹ Bug LiteLLM : la conversion chat→responses perd le credential et l'appel échoue avec
`per_user_oauth requires litellm_credential_name`. Utilisez `/v1/responses` pour ces modèles.

Les modèles Gemini consomment des tokens de raisonnement : avec un `max_tokens` trop bas, la réponse est vide.

Certains clients envoient des paramètres que Copilot refuse pour un modèle donné. Par exemple, Copilot CLI envoie
`reasoning_effort` à Gemini, d'où l'erreur `UnsupportedParamsError`. Dans ce cas, activez `drop_params` sur le modèle :
ajoutez `"drop_params": true` dans `litellm_params` à la création, ou faites
`PATCH /model/<model_id>/update` avec `{"litellm_params":{"drop_params":true}}`. On peut aussi l'activer globalement
avec `litellm_settings.drop_params: true`.

### 1.6 Procédure manuelle pas à pas dans l'interface

Cette section reprend les étapes 1.1 à 1.4 entièrement dans l'interface web, sans `curl`.
Captures faites avec LiteLLM v1.111.1 : les libellés peuvent bouger d'une version à l'autre.

**1. Se connecter.** Ouvrez http://127.0.0.1:4000/ui (`./litellm-gateway open`). Utilisateur `admin`, mot de passe =
`LITELLM_MASTER_KEY` du fichier `.env`.

![Écran de connexion](doc/image/01-login.png)

**2. Créer le credential.** Menu **Models + Endpoints** → onglet **LLM Credentials** → **Add Credential**.

![Onglet LLM Credentials](doc/image/02-credentials.png)

| Champ | Valeur |
|---|---|
| Credential Name | `<credential>`, sans espace (`ghe-copilot`). Immuable, voir 1.1 |
| Display Name | libre |
| Provider | **Github Copilot** |
| Auth Type | **Per-user GitHub OAuth** (`per_user_oauth`) |
| GitHub host | `<tenant>.ghe.com` (vide ou `github.com` pour GitHub.com) |

![Formulaire Add New Credential](doc/image/03-credential-form.png)

**3. Connecter son compte GitHub.** Sur le même onglet, le tableau **Your connections** liste les credentials
`per_user_oauth`. Cliquez **Connect** en face du credential, ouvrez `https://<tenant>.ghe.com/login/device` et saisissez
le code affiché. Le statut passe à **Connected as @votre-login** (capture de l'étape 2). Le bouton **Disconnect** révoque
la connexion ; refaites **Connect** si elle expire.

**4. Déclarer un modèle.** Onglet **Add Model** :

- **Provider** : *Github Copilot* ;
- **LiteLLM Model Name(s)** : choisissez le modèle dans la liste (`github_copilot/claude-sonnet-5.5`…). La liste
  vient du catalogue LiteLLM, pas de votre licence : vérifiez l'id dans le menu de modèles de Copilot. S'il manque, choisissez *Custom Model Name* et saisissez `github_copilot/<id>` ;
- **Model Mappings → Public Model Name** : remplacez `github_copilot/<id>` par `<id>` (`claude-sonnet-5.5`). C'est le
  nom que les outils utiliseront, et celui de `models.conf` ;
- **Existing Credentials** : le credential créé à l'étape 2. Ne remplissez pas *API Key* ni *Upstream API Base* ;
- **Add Model**. **Ne cliquez pas sur « Test Connect »** : il ignore le credential `per_user_oauth` et vise github.com
  (voir 1.4). Le test se fait à l'étape 6.

![Formulaire Add Model](doc/image/04-add-model.png)

Répétez pour chaque modèle. Ils apparaissent dans l'onglet **Deployed Models**, avec le credential dans la colonne
*Credentials* :

![Liste des modèles déclarés](doc/image/05-models-list.png)

**5. Créer la clé virtuelle des outils.** Menu **Virtual Keys** → **+ Create New Key** :

- **Owned By** : **You**. La clé est ainsi rattachée à votre utilisateur, donc à votre connexion GitHub (voir 1.3) ;
- **Team** : vide ;
- **Key Name** : `harnesses` (libre) ;
- **Models** : vide pour autoriser tous les modèles ;
- **Create Key**.

![Création de la clé virtuelle](doc/image/06-create-key.png)

La clé (`sk-…`) n'est affichée **qu'une fois** : copiez-la dans `<key-file>` sans retour à la ligne, avec des droits
restreints :

```sh
mkdir -p ~/.config/litellm && umask 077
pbpaste | tr -d '\n' > ~/.config/litellm/copilot.key   # après avoir copié la clé dans l'UI
```

**6. Tester.** Menu **Playground** : choisissez un modèle, envoyez « Réponds juste OK ». Une réponse confirme que le
credential, la connexion GitHub et le modèle fonctionnent. Le Playground utilise la session de l'UI (utilisateur `admin`) :
testez aussi la clé virtuelle avec la commande `curl` de 1.4. Le sélecteur à droite du modèle choisit l'API
(`chat/completions` par défaut) : pour les modèles GPT, passez sur l'API Responses (voir 1.5).

![Test dans le Playground](doc/image/07-playground.png)

**7. (Si besoin) Activer `drop_params` sur un modèle.** Onglet **Deployed Models** → cliquez l'id du modèle →
**Edit Settings**. Dans **LiteLLM Params**, ajoutez `"drop_params": true`, puis **Save Changes** (voir 1.5).

![Paramètre drop_params d'un modèle](doc/image/08-drop-params.png)

---

## 2. Configurer les outils installés

Pour savoir ce qui est installé : `which opencode codex claude copilot`. Seules les sections des outils présents sont utiles.

### 2.1 OpenCode (≥ 2.x)

Fichier `~/.config/opencode/opencode.jsonc`. La version 2.x utilise la clé `providers` ; l'ancienne clé `provider` est obsolète.
Il faut un provider par famille, puisque chaque famille passe par une API différente (voir 1.5) :

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "model": "litellm-claude/claude-sonnet-5.5",
  "providers": {
    "litellm-claude": {                       // Anthropic Messages API
      "name": "LiteLLM · Claude",
      "package": "@opencode/ai/providers/anthropic-compatible",
      "settings": { "baseURL": "http://127.0.0.1:4000/v1", "apiKey": "{file:~/.config/litellm/copilot.key}" },
      "models": { "claude-sonnet-5.5": {}, "claude-opus-5.5": {} }
    },
    "litellm-gpt": {                          // Responses API (seule possible pour GPT)
      "name": "LiteLLM · GPT",
      "package": "@opencode/ai/providers/openai",
      "settings": { "baseURL": "http://127.0.0.1:4000/v1", "apiKey": "{file:~/.config/litellm/copilot.key}" },
      "models": { "gpt-6.2-sol": {}, "gpt-5.3-codex": {} }
    },
    "litellm": {                              // Chat Completions (Gemini et autres)
      "name": "LiteLLM · Others",
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": { "baseURL": "http://127.0.0.1:4000/v1", "apiKey": "{file:~/.config/litellm/copilot.key}" },
      "models": { "gemini-4-neon": {} }
    }
  }
}
```

```sh
opencode models | grep litellm             # vérifie la prise en compte
opencode -m litellm-gpt/gpt-6.2-sol        # ou /models dans l'interface
```

Pour chaque nouveau modèle, il faut le déclarer dans LiteLLM **et** l'ajouter dans les `models` du bon provider.

### 2.2 Codex CLI (≥ 0.17x)

Depuis la version 0.17x, un profil est un **fichier séparé** `~/.codex/<profil>.config.toml`. Une table `[profiles.x]` dans
`config.toml` est refusée. Le `config.toml` principal, celui de la connexion ChatGPT, n'est donc pas modifié.

`~/.codex/litellm.config.toml` :

```toml
model = "gpt-5.3-codex"
model_provider = "litellm"

[features]
apps = false            # indispensable, voir ci-dessous

[model_providers.litellm]
name = "LiteLLM (Copilot)"
base_url = "http://127.0.0.1:4000/v1"
wire_api = "responses"
capabilities.remote_compaction = "unsupported"

[model_providers.litellm.auth]
command = "cat"
args = ["/Users/<you>/.config/litellm/copilot.key"]   # chemin absolu
```

```sh
codex --profile litellm                        # modèle par défaut du profil
codex --profile litellm -m claude-sonnet-5.5   # n'importe quel modèle LiteLLM
```

- Codex n'utilise que `/v1/responses`, que LiteLLM gère pour toutes les familles. Un seul profil suffit donc,
  et on en crée d'autres (`litellm-claude.config.toml`…) uniquement pour changer le modèle par défaut.
- **`features.apps = false`** : sur un compte ChatGPT avec des connecteurs (Notion, Figma, Drive…), Codex joint
  sinon leurs schémas d'outils à chaque requête. Mesuré : environ 580 Ko de schémas sur une requête de 630 Ko, soit
  environ 500 000 tokens au lieu d'environ 14 000 pour une tâche triviale, tout cela décompté du quota Copilot. Ces
  connecteurs ne fonctionnent de toute façon pas hors ChatGPT.

### 2.3 Claude Code

On utilise un fichier de réglages séparé, chargé à la demande, pour ne pas toucher à la session Claude normale.

`~/.claude/litellm.settings.json` :

```json
{
  "apiKeyHelper": "cat \"$HOME/.config/litellm/copilot.key\"",
  "env": {
    "ANTHROPIC_BASE_URL": "http://127.0.0.1:4000",
    "ANTHROPIC_DEFAULT_OPUS_MODEL": "claude-opus-5.5",
    "ANTHROPIC_DEFAULT_SONNET_MODEL": "claude-sonnet-5.5",
    "ANTHROPIC_DEFAULT_HAIKU_MODEL": "claude-haiku-5.5"
  },
  "model": "sonnet"
}
```

```sh
claude --settings ~/.claude/litellm.settings.json                # Sonnet
claude --settings ~/.claude/litellm.settings.json --model opus   # Opus
alias claude-copilot='claude --settings ~/.claude/litellm.settings.json'   # dans ~/.zshrc
```

- Claude Code parle l'API Anthropic `/v1/messages`, que LiteLLM expose nativement. Seuls les modèles Claude sont utilisables.
- Les variables `ANTHROPIC_DEFAULT_*_MODEL` traduisent les alias `opus`, `sonnet` et `haiku`, y compris pour les tâches de fond
  qui utilisent Haiku, vers les noms déclarés dans LiteLLM. Ils doivent tous figurer dans `models.conf` (donc avoir été
  déclarés par `./scripts/02-models.sh`) ; si la licence n'en propose pas un (`./litellm-setup available`), remplacez-le
  par un modèle Claude déclaré.
- `claude-copilot` est le nom de l'alias shell, et aussi un modèle déclaré dans `models.conf` (alias de
  `claude-sonnet-5.5`) : `--model claude-copilot` ou `/model claude-copilot` fonctionnent.
- `apiKeyHelper` doit pointer vers le `KEY_FILE` de `litellm-setup.conf` (par défaut `$HOME/.config/litellm/copilot.key`).
  Avec `apiKeyHelper`, `ANTHROPIC_AUTH_TOKEN` reste vide : c'est normal, Claude Code envoie la sortie de la commande comme
  clé (`Authorization: Bearer` et `x-api-key`).
- `ANTHROPIC_BASE_URL` doit avoir le port de la passerelle : `4000` par défaut, sinon `LITELLM_PORT` dans le `.env` de
  l'installation.
- Au lancement, l'avertissement « claude.ai connectors are disabled… » est normal : l'authentification passe par la clé.

**Variante sans `apiKeyHelper`** : retirez la ligne `apiKeyHelper` du fichier de réglages et passez la clé par
`ANTHROPIC_AUTH_TOKEN` au lancement. Si le fichier de clé manque, l'erreur de `cat` s'affiche directement. Ne mettez pas
la clé en clair dans le bloc `env` du fichier JSON, qui n'exécute pas `$(…)`.

```sh
alias claude-copilot='ANTHROPIC_AUTH_TOKEN="$(cat "$HOME/.config/litellm/copilot.key")" claude --settings ~/.claude/litellm.settings.json'
```

**Si ça ne marche pas**, vérifier dans l'ordre (adapter le chemin de la clé et le port) :

```sh
KEY_FILE="$HOME/.config/litellm/copilot.key"
cat "$KEY_FILE" >/dev/null && echo "1. clé lisible"                        # sinon : ./scripts/01-auth.sh
curl -s http://127.0.0.1:4000/v1/messages -H "x-api-key: $(cat "$KEY_FILE")" -H 'content-type: application/json' \
  -d '{"model":"claude-sonnet-5.5","max_tokens":20,"messages":[{"role":"user","content":"Reply OK"}]}'
                                                                           # 2. doit contenir "OK"
env | grep -E '^ANTHROPIC_(API_KEY|AUTH_TOKEN|BASE_URL)=' | cut -d= -f1    # 3. doit être vide
python3 -m json.tool ~/.claude/litellm.settings.json >/dev/null && echo "4. réglages JSON valides"
claude --settings ~/.claude/litellm.settings.json -p "Reply OK"            # 5. doit répondre OK
```

- Étape 2 en échec : le problème vient de la passerelle, pas de Claude Code (`./litellm-setup status`, section 3).
- Étape 3 non vide : une variable `ANTHROPIC_API_KEY` ou `ANTHROPIC_AUTH_TOKEN` définie dans le shell (`~/.zshrc`…)
  passe avant `apiKeyHelper` et envoie une autre clé à la passerelle. De même, `ANTHROPIC_BASE_URL` dans le shell
  peut renvoyer vers une autre URL. Les retirer, ou lancer avec `env -u ANTHROPIC_API_KEY -u ANTHROPIC_AUTH_TOKEN claude …`.
- Étape 5 en échec alors que 2 marche : dans Claude Code, `/status` affiche la source de la clé, l'URL et l'erreur
  exacte de `apiKeyHelper`.

### 2.4 GitHub Copilot CLI (`copilot` ≥ 1.0)

> Copilot CLI sait déjà parler **directement** à un tenant GHE.com (`GH_HOST=<tenant>.ghe.com copilot`, puis
> `/login`). Passer par LiteLLM n'a d'intérêt que pour centraliser les logs et la consommation, ou pour utiliser la même
> passerelle que les autres outils. Attention : dans ce mode, Copilot CLI n'affiche plus le quota Copilot.

Copilot CLI accepte un fournisseur personnalisé (« BYOK ») via des variables `COPILOT_PROVIDER_*`, qui remplacent
le routage GitHub et ne demandent pas de connexion GitHub. Ces variables ne décrivent **qu'un seul type d'API à la
fois**, alors que le bon type dépend de la famille du modèle. Le script **`./copilot-litellm`** de ce dossier fait ce choix :

```sh
./copilot-litellm                                 # claude-sonnet-5.5
./copilot-litellm gpt-6.2-sol                     # n'importe quel modèle LiteLLM
./copilot-litellm gemini-4-neon -p "résume ce repo" --allow-all-tools
```

| Modèle | `COPILOT_PROVIDER_TYPE` | `COPILOT_PROVIDER_BASE_URL` | `COPILOT_PROVIDER_WIRE_API` |
|---|---|---|---|
| `claude-*` | `anthropic` | `http://127.0.0.1:4000` | – |
| `gpt-*` | `openai` | `http://127.0.0.1:4000/v1` | `responses` |
| autres (Gemini…) | `openai` | `http://127.0.0.1:4000/v1` | – (completions) |

Dans tous les cas, `COPILOT_PROVIDER_API_KEY_COMMAND="cat <key-file>"` et `COPILOT_MODEL=<nom LiteLLM>`.
Le script cherche la clé dans `~/.config/litellm/copilot.key`, puis dans `~/.config/opencode/litellm.key`. On peut
la surcharger avec `LITELLM_KEY_FILE`, et l'URL de la passerelle avec `LITELLM_URL`. Pour un accès depuis n'importe où :
`ln -s "$PWD/copilot-litellm" ~/.local/bin/`.

Les modèles Gemini ont besoin de `drop_params` (voir 1.5).

### 2.5 Claude Desktop (inférence tierce)

> Non testé de bout en bout sur ce poste : la configuration se fait dans l'interface de l'application.

Claude Desktop peut envoyer toutes ses requêtes vers une passerelle (mode « third-party inference »). Il appelle
`/v1/messages` (comme Claude Code) et construit sa liste de modèles depuis `GET /v1/models`, en ne gardant que les noms
qui contiennent « claude ».

1. Menu **Help → Troubleshooting → Enable Developer Mode**.
2. Menu **Developer → Configure Third-Party Inference…**, section *Connection* :

   | Champ | Valeur |
   |---|---|
   | Inference provider | `Gateway` |
   | Gateway base URL | `http://127.0.0.1:4000` (**sans `/v1`** : l'app ajoute `/v1/messages`) |
   | Credential kind | `Static API key` (coller le contenu de `<key-file>`) ou `Helper script` (script qui affiche la clé, ex. `cat <key-file>`) |
   | Auth scheme | `bearer` |
   | Model list | vide : la liste est lue sur la passerelle |

3. **Apply Changes** : l'application redémarre dans ce mode.

Points d'attention :

- **`http://` en local n'est pas garanti.** La doc Anthropic ne précise pas si une URL locale en `http://` est acceptée
  (la doc LiteLLM l'utilise, d'autres guides exigent `https://`). En cas de refus, placer un proxy HTTPS local
  (ex. Caddy) devant LiteLLM.
- **Seuls les modèles Claude** sont proposés ; GPT et Gemini sont filtrés par l'application.
- Les onglets Chat, Cowork et Code passent par la passerelle ; les connecteurs intégrés (GitHub, Microsoft 365,
  recherche web) restent exécutés par l'application.
- Dans ce mode, on n'est plus connecté à claude.ai (ni historique ni projets). Pour revenir : choisir la connexion
  Anthropic sur l'écran de connexion ; les données sont conservées (profil séparé dans
  `~/Library/Application Support/Claude-3p`).
- Vérifier que les requêtes arrivent : interface LiteLLM (`/ui` → *Logs*) ou requête de consommation de la section 3.

Références : [Claude Desktop – Gateway](https://claude.com/docs/third-party/claude-desktop/gateway),
[configuration dans l'app](https://claude.com/docs/third-party/claude-desktop/in-app-configuration.md),
[LiteLLM – Connect Claude Desktop](https://docs.litellm.ai/docs/proxy/client_setup/claude_desktop).

### 2.6 Autres clients

- **Client compatible OpenAI** : base URL `http://127.0.0.1:4000/v1`, clé = contenu de `<key-file>`. Pour les modèles GPT,
  le client doit utiliser l'API Responses (voir 1.5).
- **Client compatible Anthropic** : base URL `http://127.0.0.1:4000`, clé dans `x-api-key` ou `Authorization: Bearer`.

---

## 3. Dépannage

| Symptôme | Cause / solution |
|---|---|
| Les appels partent vers github.com au lieu de `<tenant>.ghe.com` | Le modèle n'est pas lié au credential (`litellm_credential_name`), ou il est appelé avec la master key ou depuis « Test connection ». Les logs montrent alors `authenticator.py: No existing access token found`. |
| `Connect GitHub Copilot for credential …` | L'utilisateur lié à la clé n'est pas connecté : faire **Connect** dans l'UI (1.2). |
| `per_user_oauth requires litellm_credential_name` sur un modèle GPT | Appel via `/v1/chat/completions` : passer par `/v1/responses` (1.5). |
| Consommation de tokens énorme avec Codex | Ajouter `features.apps = false` au profil (2.2). |
| `UnsupportedParamsError: … reasoning_effort` (Copilot CLI + Gemini) | Activer `drop_params` sur le modèle (1.5). |
| `Your role=unknown` / `Only proxy admin…` (401) sur une installation neuve | La clé appartient à `default_user_id`, qui n'existe qu'après une première connexion à l'UI : relancer `./scripts/01-auth.sh`, qui crée l'utilisateur. |
| `invalid api key provided` | L'outil lit un autre fichier que `KEY_FILE`, ou la clé vient d'une autre installation : relancer `./scripts/01-auth.sh` et pointer l'outil vers `KEY_FILE`. |
| Credentials illisibles après réinstallation | `LITELLM_SALT_KEY` a changé : restaurer l'ancien `.env`. |

Consommation récente par modèle :

```sh
docker compose -f docker-compose.quickstart.yml exec db psql -U litellm -d litellm -c \
  "select model_group, call_type, count(*), sum(prompt_tokens) from \"LiteLLM_SpendLogs\"
   where \"startTime\" > now() - interval '1 hour' group by 1,2 order by 1;"
```

Pour une configuration stable, épinglez une version de l'image LiteLLM au lieu de `latest`.
