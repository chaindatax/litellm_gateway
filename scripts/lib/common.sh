# shellcheck shell=sh
# Shared code for litellm-setup and scripts/NN-*.sh. Not meant to be run directly.
# The caller sets REPO_DIR (folder holding models.conf and litellm-setup.conf) before sourcing it.
#
# Finds the LiteLLM gateway wherever it was installed:
#   1. LITELLM_DIR (environment or litellm-setup.conf)
#   2. this repository, if it holds the .env of the install
#   3. ~/litellm-gateway (default folder of the official quickstart), then ./litellm-gateway
#   4. the folder recorded on the running LiteLLM container (docker compose label)
# The master key and the port are read from the running container when there is one, else from <dir>/.env.
set -eu
# a failing API call inside a pipeline must stop the script, not feed an error body to the JSON parser
(set -o pipefail) 2>/dev/null && set -o pipefail

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then B='\033[1m' G='\033[32m' Y='\033[33m' R='\033[31m' N='\033[0m'; else B='' G='' Y='' R='' N=''; fi
say()  { printf "${B}==> %s${N}\n" "$*"; }
ok()   { printf "    ${G}✓${N} %s\n" "$*"; }
warn() { printf "    ${Y}!${N} %s\n" "$*" >&2; }
die()  { printf "${R}Error:${N} %s\n" "$*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "curl is required"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
cd "$REPO_DIR"

# ---------- settings: environment > litellm-setup.conf > defaults ----------
_env_GHE_HOST="${GHE_HOST:-}"; _env_CREDENTIAL_NAME="${CREDENTIAL_NAME:-}"; _env_LITELLM_USER="${LITELLM_USER:-}"
_env_KEY_FILE="${KEY_FILE:-}"; _env_LITELLM_URL="${LITELLM_URL:-}"; _env_MODELS_FILE="${MODELS_FILE:-}"
_env_LITELLM_DIR="${LITELLM_DIR:-}"
GHE_HOST='' CREDENTIAL_NAME='' LITELLM_USER='' KEY_FILE='' LITELLM_URL='' MODELS_FILE='' LITELLM_DIR=''
CONF_FILE=''
if [ -f "$REPO_DIR/litellm-setup.conf" ]; then CONF_FILE="$REPO_DIR/litellm-setup.conf"; . "$CONF_FILE"; fi
LITELLM_DIR="${_env_LITELLM_DIR:-$LITELLM_DIR}"

envval() { grep "^$1=" "$2" 2>/dev/null | head -n1 | cut -d= -f2- | sed -e "s/^['\"]//" -e "s/['\"]\$//" || true; }
has_env() { [ -n "$1" ] && [ -f "$1/.env" ] && grep -q '^LITELLM_MASTER_KEY=.' "$1/.env"; }

HAS_DOCKER=''
command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1 && HAS_DOCKER=1
running_dirs() {
  [ -n "$HAS_DOCKER" ] || return 0
  docker ps --filter label=com.docker.compose.service=litellm \
    --format '{{index .Labels "com.docker.compose.project.working_dir"}}' 2>/dev/null || true
}

GW_DIR=''
if [ -n "$LITELLM_DIR" ]; then
  has_env "$LITELLM_DIR" || die "LITELLM_DIR=$LITELLM_DIR has no .env with LITELLM_MASTER_KEY"
  GW_DIR=$LITELLM_DIR
else
  for d in "$REPO_DIR" "$HOME/litellm-gateway" "$PWD/litellm-gateway" $(running_dirs); do
    if has_env "$d"; then GW_DIR=$d; break; fi
  done
fi
if [ -z "$CONF_FILE" ] && [ -n "$GW_DIR" ] && [ -f "$GW_DIR/litellm-setup.conf" ]; then
  CONF_FILE="$GW_DIR/litellm-setup.conf"; . "$CONF_FILE"
fi

# ---------- running containers ----------
PROJECT=''; [ -n "$GW_DIR" ] && PROJECT=$(envval COMPOSE_PROJECT_NAME "$GW_DIR/.env")
find_cid() {  # find_cid <service>
  [ -n "$HAS_DOCKER" ] || return 0
  docker ps -q --filter "label=com.docker.compose.service=$1" ${PROJECT:+--filter "label=com.docker.compose.project=$PROJECT"} 2>/dev/null || true
}
LITELLM_CID=$(find_cid litellm); DB_CID=$(find_cid db)
if [ "$(printf '%s\n' "$LITELLM_CID" | awk 'NF' | wc -l)" -gt 1 ]; then
  [ -n "$_env_LITELLM_URL$LITELLM_URL" ] || die "several LiteLLM gateways are running: set LITELLM_DIR to the folder of the one to configure"
  LITELLM_CID=''; DB_CID=''
fi
[ "$(printf '%s\n' "$DB_CID" | awk 'NF' | wc -l)" -le 1 ] || DB_CID=''
if [ -n "$LITELLM_CID" ] && [ -z "$PROJECT" ]; then
  PROJECT=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$LITELLM_CID")
  DB_CID=$(find_cid db)
fi

# ---------- master key and URL ----------
MK=''; PORT=''
if [ -n "$LITELLM_CID" ]; then
  MK=$(docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}' "$LITELLM_CID" | grep '^LITELLM_MASTER_KEY=' | cut -d= -f2- || true)
  PORT=$(docker port "$LITELLM_CID" 4000 2>/dev/null | head -n1 | sed 's/.*://' || true)
fi
if [ -n "$GW_DIR" ]; then
  _mk=$(envval LITELLM_MASTER_KEY "$GW_DIR/.env")
  if [ -z "$MK" ]; then MK=$_mk
  elif [ "$MK" != "$_mk" ]; then warn "$GW_DIR/.env does not match the running gateway: using the running gateway's master key"; fi
  [ -n "$PORT" ] || PORT=$(envval LITELLM_PORT "$GW_DIR/.env")
fi
[ -n "$MK" ] || die "LiteLLM gateway not found (no running container, no .env in ${LITELLM_DIR:-$REPO_DIR, ~/litellm-gateway or ./litellm-gateway}).
       Start it, or set LITELLM_DIR=<install folder> (environment or litellm-setup.conf)."

GHE_HOST="${_env_GHE_HOST:-$GHE_HOST}"
CREDENTIAL_NAME="${_env_CREDENTIAL_NAME:-${CREDENTIAL_NAME:-ghe-copilot}}"
LITELLM_USER="${_env_LITELLM_USER:-${LITELLM_USER:-default_user_id}}"
KEY_FILE="${_env_KEY_FILE:-${KEY_FILE:-$HOME/.config/litellm/copilot.key}}"
LITELLM_URL="${_env_LITELLM_URL:-${LITELLM_URL:-http://127.0.0.1:${PORT:-4000}}}"
MODELS_FILE="${_env_MODELS_FILE:-${MODELS_FILE:-./models.conf}}"
CRED_URL=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$CREDENTIAL_NAME")

where() {  # one line telling which install is being configured (never prints secrets)
  printf "    gateway %s  (install: %s%s)\n" "$LITELLM_URL" "${GW_DIR:-unknown folder}" "${LITELLM_CID:+, container running}"
}

# api METHOD PATH [JSON] [TOKEN] -> body on stdout; fails on HTTP >= 400
api() {
  _tok="${4:-$MK}"
  _out=$(curl -sS -m 120 -w '\n%{http_code}' -X "$1" "$LITELLM_URL$2" \
    -H "Authorization: Bearer $_tok" -H 'Content-Type: application/json' ${3:+-d "$3"}) || return 1
  _code=$(printf '%s' "$_out" | tail -n1); _body=$(printf '%s' "$_out" | sed '$d')
  printf '%s' "$_body"
  [ "$_code" -lt 400 ] || { printf "${R}Error:${N} %s %s -> HTTP %s: %s\n" "$1" "$2" "$_code" "$_body" >&2; return 1; }
}

# model_info -> JSON of GET /model/info. A gateway with no model yet answers HTTP 500
# "LLM Model List not loaded": treat it as an empty list.
model_info() {
  if _mi=$(api GET /model/info 2>/dev/null); then printf '%s' "$_mi"; return; fi
  case "$_mi" in
    *"Model List not loaded"*) printf '{"data":[]}' ;;
    *) api GET /model/info >/dev/null; return 1 ;;
  esac
}
# json PYCODE [ARGS] - runs PYCODE with d = JSON from stdin; empty stdin (a failed API call) fails quietly
json() { _py=$1; shift; python3 -c "import json,sys; r=sys.stdin.read(); r.strip() or sys.exit(1); d=json.loads(r); $_py" "$@"; }

models_list() {  # prints "<name>[=<copilot-id>] <flags>" lines from MODELS_FILE
  [ -f "$MODELS_FILE" ] || die "$MODELS_FILE not found"
  sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$MODELS_FILE" | awk 'NF'
}

wait_gateway() {
  i=0
  until curl -s -m 5 -o /dev/null "$LITELLM_URL/health/liveliness"; do
    i=$((i+1)); [ $i -lt 30 ] || die "gateway not reachable at $LITELLM_URL - start it (./litellm-gateway up) or set LITELLM_URL"
    sleep 2
  done
}

# ---------- steps ----------
do_credential() {
  say "Credential '$CREDENTIAL_NAME'"
  existing=$(api GET /credentials | json "
c=[x for x in d.get('credentials',[]) if x['credential_name']==sys.argv[1]]
print(json.dumps(c[0]['credential_values']) if c else '')" "$CREDENTIAL_NAME")
  if [ -n "$existing" ]; then
    ok "already exists: $existing"
    return
  fi
  [ -n "$GHE_HOST" ] || die "GHE_HOST is not set (e.g. GHE_HOST=mycompany.ghe.com, or github.com)"
  body=$(python3 -c 'import json,sys;print(json.dumps({"credential_name":sys.argv[1],"credential_info":{"custom_llm_provider":"GITHUB_COPILOT"},"credential_values":{"github_copilot_host":sys.argv[2],"github_copilot_auth_type":"per_user_oauth"}}))' "$CREDENTIAL_NAME" "$GHE_HOST")
  api POST /credentials "$body" >/dev/null
  ok "created (host $GHE_HOST, per_user_oauth)"
}

# The quickstart admin user (default_user_id) only exists once someone has logged into the UI. A key owned by a
# missing user has role "unknown" and cannot use the per-user GitHub connection: create the user like the UI does.
ensure_user() {
  if _ui=$(api GET "/user/info?user_id=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$LITELLM_USER")" 2>/dev/null); then
    return 0
  fi
  case "$_ui" in *"not found"*) ;; *) api GET "/user/info?user_id=$LITELLM_USER" >/dev/null; return 1 ;; esac
  body=$(python3 -c 'import json,sys;print(json.dumps({"user_id":sys.argv[1],"user_role":"proxy_admin","auto_create_key":False}))' "$LITELLM_USER")
  api POST /user/new "$body" >/dev/null
  ok "user $LITELLM_USER created (proxy_admin, as the UI does on first login)"
}

key_valid() { [ -s "$KEY_FILE" ] && api GET /key/info "" "$(cat "$KEY_FILE")" >/dev/null 2>&1; }

do_key() {
  say "Virtual key ($KEY_FILE)"
  ensure_user
  if key_valid; then ok "existing key is valid"; return; fi
  [ -s "$KEY_FILE" ] && warn "key in $KEY_FILE is not accepted by this gateway, creating a new one"
  body=$(python3 -c 'import json,sys;print(json.dumps({"user_id":sys.argv[1],"key_alias":"harnesses-"+sys.argv[2]}))' "$LITELLM_USER" "$(date +%Y%m%d%H%M%S)")
  key=$(api POST /key/generate "$body" | json 'print(d["key"])')
  mkdir -p "$(dirname "$KEY_FILE")"
  (umask 077; printf '%s' "$key" > "$KEY_FILE")
  ok "created for user $LITELLM_USER, saved to $KEY_FILE (mode 600)"
}

connected() {
  api GET /credentials/user_connections "" "$(cat "$KEY_FILE")" | json "
c=[x for x in d.get('connections',[]) if x['credential_name']==sys.argv[1] and x.get('connected')]
print(c[0].get('github_login') if c else '')" "$CREDENTIAL_NAME"
}

do_connect() {
  say "GitHub connection for '$CREDENTIAL_NAME'"
  key_valid || die "no valid virtual key: run scripts/01-auth.sh first"
  ensure_user
  KEY=$(cat "$KEY_FILE")
  login=$(connected)
  if [ -n "$login" ]; then ok "already connected as $login"; return; fi
  start=$(api POST "/credentials/$CRED_URL/user_connection/start" "" "$KEY")
  uri=$(printf '%s' "$start" | json 'print(d["verification_uri"])')
  code=$(printf '%s' "$start" | json 'print(d["user_code"])')
  interval=$(printf '%s' "$start" | json 'print(d.get("interval") or 5)')
  handle=$(printf '%s' "$start" | json 'print(d["flow_handle"])')
  printf '\n    Open  \033[1m%s\033[0m\n    Code  \033[1m%s\033[0m\n\n' "$uri" "$code"
  command -v pbcopy >/dev/null 2>&1 && printf '%s' "$code" | pbcopy && echo "    (code copied to clipboard)"
  command -v open >/dev/null 2>&1 && open "$uri" 2>/dev/null || true
  body=$(python3 -c 'import json,sys;print(json.dumps({"flow_handle":sys.argv[1]}))' "$handle")
  while :; do
    sleep "$interval"
    res=$(api POST "/credentials/$CRED_URL/user_connection/poll" "$body" "$KEY")
    status=$(printf '%s' "$res" | json 'print(d["status"])')
    case "$status" in
      connected) ok "connected as $(printf '%s' "$res" | json 'print(d.get("github_login"))')"; return ;;
      pending) printf '.' ;;
      slow_down) interval=$((interval + 5)) ;;
      no_copilot_seat) die "this GitHub account has no Copilot seat on $GHE_HOST" ;;
      *) die "device flow ended with status '$status' - run scripts/01-auth.sh again" ;;
    esac
  done
}

do_models() {
  say "Models from $MODELS_FILE"
  existing=$(model_info | json 'print("\n".join(sorted({m["model_name"] for m in d["data"]})))')
  models_list | while read -r entry flags; do
    id=${entry%%=*}; target=${entry#*=}   # "name=copilot-id" declares an alias; plain "id" uses the id as name
    if printf '%s\n' "$existing" | grep -qxF "$id"; then ok "$id (already registered)"; continue; fi
    body=$(python3 -c '
import json,sys
p={"model":"github_copilot/"+sys.argv[4],"litellm_credential_name":sys.argv[2]}
if "drop_params" in sys.argv[3].split(): p["drop_params"]=True
print(json.dumps({"model_name":sys.argv[1],"litellm_params":p}))' "$id" "$CREDENTIAL_NAME" "${flags:-}" "$target")
    api POST /model/new "$body" >/dev/null && ok "$id added${flags:+ ($flags)}"
  done
}

do_test() {
  say "Testing models (through $LITELLM_URL with the virtual key)"
  key_valid || die "no valid virtual key: run scripts/01-auth.sh first"
  [ -n "$(connected)" ] || die "GitHub not connected for '$CREDENTIAL_NAME': run scripts/01-auth.sh and enter the code"
  KEY=$(cat "$KEY_FILE"); rc=0
  models_list | { while read -r entry flags; do
    id=${entry%%=*}
    # chat/completions first, then the Responses API (GPT, Grok... are Responses-only on Copilot)
    body=$(python3 -c 'import json,sys;print(json.dumps({"model":sys.argv[1],"max_tokens":1000,"messages":[{"role":"user","content":"Reply with just: OK"}]}))' "$id")
    out=$(api POST /v1/chat/completions "$body" "$KEY" 2>/dev/null | json 'print((d["choices"][0]["message"]["content"] or "").strip())' 2>/dev/null) || out=""
    api_name=chat
    if [ -z "$out" ]; then
      body=$(python3 -c 'import json,sys;print(json.dumps({"model":sys.argv[1],"input":"Reply with just: OK"}))' "$id")
      out=$(api POST /v1/responses "$body" "$KEY" 2>/dev/null | json '
t=[c.get("text") for o in d.get("output",[]) for c in (o.get("content") or []) if c.get("type")=="output_text"]
print("".join(t).strip())' 2>/dev/null) || out=""
      api_name=responses
    fi
    if [ -n "$out" ]; then ok "$id [$api_name] -> $out"; else warn "$id [$api_name] FAILED"; rc=1; fi
  done; exit $rc; }
}

do_available() {
  say "Copilot models available to $LITELLM_USER through '$CREDENTIAL_NAME'"
  [ -n "$LITELLM_CID" ] && [ -n "$DB_CID" ] || die "gateway containers not found (docker ps): 'available' needs docker access"
  b64=$(docker exec -i "$DB_CID" psql -U litellm -d litellm -At -c \
    "select credential_b64 from \"LiteLLM_UserProviderCredentials\" where credential_name='$(printf '%s' "$CREDENTIAL_NAME" | sed "s/'/''/g")' and user_id='$LITELLM_USER'")
  [ -n "$b64" ] || die "no GitHub connection stored: run scripts/01-auth.sh first"
  # Best effort: relies on LiteLLM internals (tested with LiteLLM latest, Dec 2026)
  docker exec -i -e CRED_B64="$b64" -e CRED_NAME="$CREDENTIAL_NAME" -e LUSER="$LITELLM_USER" "$LITELLM_CID" \
    /app/.venv/bin/python - <<'EOF' 2>&1 | grep -v '^[[:space:]]*$'
import asyncio, json, os
from litellm.proxy.common_utils.encrypt_decrypt_utils import decrypt_value_helper
from litellm.llms.github_copilot.github_host import github_host_endpoints
from litellm.llms.github_copilot.per_user_auth import aresolve_copilot_user_session, _new_async_github_client
from litellm.llms.github_copilot.common_utils import get_copilot_default_headers

raw = decrypt_value_helper(os.environ["CRED_B64"], key="credential_b64", exception_type="debug", return_original_value=False)
data = json.loads(raw) if isinstance(raw, str) else raw

async def main():
    ep = github_host_endpoints(data.get("github_host") or "github.com")
    s = await aresolve_copilot_user_session(user_id=os.environ["LUSER"], github_token=data["access_token"],
                                            credential_name=os.environ["CRED_NAME"], endpoints=ep)
    r = await _new_async_github_client().get(s.api_base + "/models", headers=get_copilot_default_headers(s.token))
    r.raise_for_status()
    print("    %-32s %-14s %s" % ("id", "vendor", "api"))
    for m in sorted(r.json().get("data", []), key=lambda m: (m.get("vendor") or "", m["id"])):
        if m.get("capabilities", {}).get("type") != "chat" or not m.get("model_picker_enabled"):
            continue
        print("    %-32s %-14s %s" % (m["id"], m.get("vendor") or "", ", ".join(m.get("supported_endpoints") or [])))

asyncio.run(main())
EOF
  echo "    (chat models shown in the Copilot model picker; add ids to $MODELS_FILE then scripts/02-models.sh)"
}

do_export() {
  say "Exporting registered models to $MODELS_FILE"
  tmp=$(mktemp)
  {
    sed -n '1,/^$/p' "$MODELS_FILE" 2>/dev/null | grep '^#' || true
    echo
    model_info | json '
seen=set()
for m in d["data"]:
    p=m["litellm_params"]; mod=p.get("model","")
    if not mod.startswith("github_copilot/") or m["model_name"] in seen: continue
    seen.add(m["model_name"])
    cid=mod.split("/",1)[1]
    print((cid if m["model_name"]==cid else m["model_name"]+"="+cid) + (" drop_params" if p.get("drop_params") else ""))'
  } > "$tmp"
  mv "$tmp" "$MODELS_FILE"
  ok "$(models_list | wc -l | tr -d ' ') models written"
}

do_status() {
  say "Gateway $LITELLM_URL"
  api GET /credentials | json '
for c in d.get("credentials",[]): print("    credential:", c["credential_name"], json.dumps(c["credential_values"]))'
  if key_valid; then
    ok "virtual key valid ($KEY_FILE)"
    login=$(connected); [ -n "$login" ] && ok "GitHub connected as $login" || warn "GitHub not connected (scripts/01-auth.sh)"
  else warn "no valid virtual key in $KEY_FILE (scripts/01-auth.sh)"; fi
  model_info | json '
import collections
c=collections.Counter(m["model_name"] for m in d["data"])
for n,k in sorted(c.items()): print("    model:", n, "(x%d deployments)" % k if k>1 else "")'
}

