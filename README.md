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

## 0. Installation par un agent (recommandé)

Un agent de code installe et configure tout en suivant [`AGENT_SETUP.md`](AGENT_SETUP.md) : passerelle, credential,
connexion GitHub, modèles, puis configuration des outils installés sur le poste.

Prérequis : Docker Desktop, Podman ou Rancher Desktop (avec Compose v2), `curl`, `python3`, et un agent de code
(Copilot CLI, Claude Code, Codex, OpenCode…).

1. Cloner le dépôt et ouvrir un agent **dans ce dossier** :

   ```sh
   git clone git@github.com:chaindatax/litellm_gateway.git && cd litellm_gateway
   copilot          # ou : claude, codex, opencode
   ```

2. Coller la consigne suivante :

   ```text
   Lis AGENT_SETUP.md et exécute-le de bout en bout pour installer et configurer la passerelle sur ce poste.
   ```

3. Répondre aux questions de l'agent : host GitHub (`<tenant>.ghe.com` ou `github.com`), nom du credential,
   outils à configurer, modèles à déclarer.

4. **Connexion GitHub** : l'agent affiche une URL (`https://<tenant>.ghe.com/login/device`) et un code. Ouvrir l'URL,
   saisir le code et valider ; l'agent reprend seul ensuite.

5. Lire le compte rendu final : modèles testés, outils configurés et commandes pour les lancer.

L'agent doit exécuter des commandes shell, Docker et réseau (`127.0.0.1`, GitHub) : accepter ses demandes
d'autorisation. Il ne doit jamais afficher les clés ni régénérer `.env`, et demande avant de modifier une
configuration d'outil existante.

Contenu du dossier :

| Fichier | Rôle |
|---|---|
| `AGENT_SETUP.md` | Instructions suivies par l'agent pour l'installation et la configuration |
| `docker-compose.quickstart.yml`, `quickstart.sh`, `litellm-gateway` | La passerelle (LiteLLM + Postgres) |
| `scripts/01-credential.sh` … `05-test.sh` | Un script par étape de configuration de LiteLLM (1.0 bis) |
| `litellm-setup`, `litellm-setup.conf.example` | Toutes les étapes d'un coup, et les réglages du poste |
| `models.conf` | Liste des modèles à déclarer (versionnée, partagée entre postes) |
| `copilot-litellm` | Lanceur Copilot CLI via la passerelle (2.4) |

Les fichiers `.env`, `litellm-setup.conf` et `litellm-gateway` sont propres à chaque poste et ne sont pas versionnés.

---

## 1. Installation manuelle

Cette procédure fait la même chose que l'agent, à la main : démarrer la passerelle, puis la configurer par l'API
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

### 1.0 bis Configurer LiteLLM avec un script par étape

Les étapes 1.1 à 1.4 existent aussi en scripts, à lancer dans l'ordre. Chacun est idempotent : il ne refait pas ce
qui existe déjà et peut être relancé sans risque.

```sh
cp litellm-setup.conf.example litellm-setup.conf && $EDITOR litellm-setup.conf   # GHE_HOST, CREDENTIAL_NAME, KEY_FILE
./scripts/01-credential.sh   # crée le credential GitHub Copilot (per_user_oauth)            → 1.1
./scripts/02-key.sh          # crée la clé virtuelle et l'écrit dans KEY_FILE (droits 600)    → 1.3
./scripts/03-connect.sh      # connexion GitHub : affiche une URL et un code, attend la validation → 1.2
./scripts/04-models.sh       # déclare les modèles de models.conf (ne nécessite que le credential) → 1.4
./scripts/05-test.sh         # appelle chaque modèle avec la clé virtuelle
./litellm-setup status       # état ; ./litellm-setup available liste les modèles de la licence
```

Les scripts trouvent la passerelle où qu'elle soit installée, dans cet ordre : `LITELLM_DIR` (variable
d'environnement ou `litellm-setup.conf`), ce dossier, `~/litellm-gateway` (dossier par défaut du quickstart officiel),
`./litellm-gateway`, puis le dossier enregistré sur le conteneur LiteLLM en cours d'exécution. La master key et le port
sont lus sur le conteneur s'il tourne, sinon dans le `.env` de l'installation. Ils peuvent donc être lancés depuis un
clone de ce dépôt séparé de l'installation, sans rien copier. Si plusieurs passerelles tournent, préciser
`LITELLM_DIR=<dossier>`.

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
  "apiKeyHelper": "cat /Users/<you>/.config/litellm/copilot.key",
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
  qui utilisent Haiku, vers les noms déclarés dans LiteLLM.
- Au lancement, l'avertissement « claude.ai connectors are disabled… » est normal : l'authentification passe par la clé.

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
| Credentials illisibles après réinstallation | `LITELLM_SALT_KEY` a changé : restaurer l'ancien `.env`. |

Consommation récente par modèle :

```sh
docker compose -f docker-compose.quickstart.yml exec db psql -U litellm -d litellm -c \
  "select model_group, call_type, count(*), sum(prompt_tokens) from \"LiteLLM_SpendLogs\"
   where \"startTime\" > now() - interval '1 hour' group by 1,2 order by 1;"
```

Pour une configuration stable, épinglez une version de l'image LiteLLM au lieu de `latest`.
