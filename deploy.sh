#!/usr/bin/env bash
# Deploy Xray (VLESS + REALITY + gRPC) via Docker Compose.
# - If .env exists → reuse it (stable credentials / link).
# - If not → generate secrets, write .env, render config, print VLESS URI.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT_DIR"

ENV_FILE=".env"
TEMPLATE="xray/config.json.template"
CONFIG="xray/config.json"
COMPOSE_IMAGE="teddysun/xray:latest"

log() { printf '==> %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "'$1' is required but not found"
}

compose() {
  if command -v docker-compose >/dev/null 2>&1; then
    docker-compose "$@"
  elif docker compose version >/dev/null 2>&1; then
    docker compose "$@"
  else
    die "Neither 'docker-compose' nor 'docker compose' is available"
  fi
}

detect_server_ip() {
  if [[ -n "${SERVER_IP:-}" ]]; then
    printf '%s\n' "$SERVER_IP"
    return
  fi
  local ip=""
  ip="$(curl -4 -fsS --max-time 5 ifconfig.me 2>/dev/null || true)"
  if [[ -z "$ip" ]]; then
    ip="$(curl -4 -fsS --max-time 5 icanhazip.com 2>/dev/null || true)"
  fi
  if [[ -z "$ip" ]]; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}')"
  fi
  [[ -n "$ip" ]] || die "Could not detect SERVER_IP. Set it in .env"
  printf '%s\n' "$ip"
}

generate_env() {
  log "No .env found — generating credentials..."
  need_cmd openssl
  need_cmd docker

  local uuid short_id key_out private_key public_key
  if command -v uuidgen >/dev/null 2>&1; then
    uuid="$(uuidgen | tr '[:upper:]' '[:lower:]')"
  else
    uuid="$(cat /proc/sys/kernel/random/uuid)"
  fi
  short_id="$(openssl rand -hex 8)"

  log "Generating REALITY keypair (xray x25519)..."
  docker pull "$COMPOSE_IMAGE" >/dev/null
  key_out="$(docker run --rm "$COMPOSE_IMAGE" xray x25519)"
  private_key="$(printf '%s\n' "$key_out" | awk -F': ' '/PrivateKey/{print $2; exit}')"
  public_key="$(printf '%s\n' "$key_out" | awk -F': ' '/PublicKey|Password/{print $2; exit}')"
  [[ -n "$private_key" && -n "$public_key" ]] || die "Failed to parse x25519 output:\n$key_out"

  cat > "$ENV_FILE" <<EOF
UUID=${uuid}
PORT=8443
PRIVATE_KEY=${private_key}
PUBLIC_KEY=${public_key}
SHORT_ID=${short_id}
SNI=www.wikipedia.org
SERVICE_NAME=grpc-tunnel
SERVER_IP=
EOF
  log "Wrote $ENV_FILE"
}

load_env() {
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
  [[ -n "${UUID:-}" && -n "${PRIVATE_KEY:-}" && -n "${PUBLIC_KEY:-}" ]] \
    || die ".env is incomplete — check UUID / keys"
  : "${PORT:=8443}"
  : "${SNI:=www.wikipedia.org}"
  : "${SERVICE_NAME:=grpc-tunnel}"
  : "${SHORT_ID:=}"
  [[ -n "$SHORT_ID" ]] || die "SHORT_ID is empty in .env"
}

render_config() {
  need_cmd envsubst
  [[ -f "$TEMPLATE" ]] || die "Missing $TEMPLATE"
  log "Rendering $CONFIG from template..."
  export UUID PORT PRIVATE_KEY SHORT_ID SNI SERVICE_NAME
  envsubst '${UUID} ${PORT} ${PRIVATE_KEY} ${SHORT_ID} ${SNI} ${SERVICE_NAME}' \
    < "$TEMPLATE" > "$CONFIG"
}

print_link() {
  local host="$1"
  local name="xray-vless-reality"
  local link

  link="vless://${UUID}@${host}:${PORT}"
  link+="?encryption=none"
  link+="&security=reality"
  link+="&sni=${SNI}"
  link+="&fp=chrome"
  link+="&pbk=${PUBLIC_KEY}"
  link+="&sid=${SHORT_ID}"
  link+="&type=grpc"
  link+="&serviceName=${SERVICE_NAME}"
  link+="&mode=gun"
  link+="#${name}"

  printf '%s\n' "$link" | tee connection.txt >/dev/null
  cat <<EOF

========================================
  VLESS link (import into Happ)
========================================
${link}
========================================
Also saved to: connection.txt
EOF
}

# --- main ---
need_cmd docker

if [[ ! -f "$ENV_FILE" ]]; then
  generate_env
else
  log "Using existing $ENV_FILE (credentials will not be regenerated)"
fi

load_env
render_config

if command -v systemctl >/dev/null 2>&1; then
  if systemctl is-active --quiet docker 2>/dev/null; then
    :
  else
    log "Starting Docker service..."
    systemctl start docker || true
  fi
fi

log "Pulling image..."
compose pull

log "Starting Xray..."
compose up -d

log "Waiting for container..."
sleep 2

log "Validating config inside container..."
docker exec xray-server xray run -test -config /etc/xray/config.json

log "Container status:"
docker ps --filter name=xray-server

host="$(detect_server_ip)"
print_link "$host"

log "Deployment completed successfully."
