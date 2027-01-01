#!/usr/bin/env bash
set -euo pipefail

echo "=== Configurando N.O.V.A. ==="

if [ ! -f .env ] && [ -f .env.example ]; then
  cp .env.example .env
  echo "[OK] Creado .env a partir de .env.example"
fi

mkdir -p secrets

if [ ! -s secrets/searxng_secret.txt ]; then
  openssl rand -hex 32 > secrets/searxng_secret.txt
  chmod 600 secrets/searxng_secret.txt
  echo "[OK] Generado secrets/searxng_secret.txt"
fi

if [ ! -s secrets/nvidia_api_key.txt ]; then
  if [ -f .env ] && grep -q '^NVIDIA_API_KEY=.\+' .env; then
    grep '^NVIDIA_API_KEY=' .env | cut -d'=' -f2- > secrets/nvidia_api_key.txt
    chmod 600 secrets/nvidia_api_key.txt
    echo "[OK] Copiado NVIDIA_API_KEY desde .env a secrets/nvidia_api_key.txt"
  else
    touch secrets/nvidia_api_key.txt
    chmod 600 secrets/nvidia_api_key.txt
    echo "[AVISO] secrets/nvidia_api_key.txt está vacío. Pega ahí tu clave de NVIDIA si la vas a usar."
  fi
fi

# 3. Funciones  verificar y guardar puertos libres
port_in_use() {
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1
  elif command -v ss >/dev/null 2>&1; then
    ss -tlnH "sport = :$port" 2>/dev/null | grep -q .
  else
    (echo >/dev/tcp/127.0.0.1/"$port") >/dev/null 2>&1
  fi
}

set_env_var() {
  local key="$1"
  local val="$2"
  if grep -q "^${key}=" .env 2>/dev/null; then
    local tmp
    tmp=$(mktemp)
    awk -v k="$key" -v v="$val" 'BEGIN{FS=OFS="="} $1==k{$0=k"="v} {print}' .env > "$tmp"
    mv "$tmp" .env
  else
    echo "${key}=${val}" >> .env
  fi
}

ensure_free_port() {
  local var_name="$1"
  local default_port="$2"
  local current_port="$default_port"

  if [ -f .env ] && grep -q "^${var_name}=[0-9]\+" .env; then
    current_port=$(grep "^${var_name}=" .env | cut -d'=' -f2 | tr -d '[:space:]')
  fi

  local port="$current_port"
  while port_in_use "$port"; do
    echo "[AVISO] El puerto $port ($var_name) está ocupado. Probando $((port + 1))..."
    port=$((port + 1))
  done

  set_env_var "$var_name" "$port"
  echo "[OK] $var_name=$port"
}

ensure_free_port "WEBUI_PORT" 3000
ensure_free_port "JENKINS_PORT" 8080
ensure_free_port "OLLAMA_PORT" 11434

# 4. Validar y levantar contenedores
echo "=== Validando y levantando servicios ==="
docker compose config --quiet
docker compose up -d --remove-orphans

WEBUI_P=$(grep '^WEBUI_PORT=' .env | cut -d'=' -f2)
JENKINS_P=$(grep '^JENKINS_PORT=' .env | cut -d'=' -f2)
OLLAMA_P=$(grep '^OLLAMA_PORT=' .env | cut -d'=' -f2)

echo ""
echo "=== Listo ==="
echo "  Open WebUI: http://localhost:${WEBUI_P}"
echo "  Jenkins:    http://localhost:${JENKINS_P}"
echo "  Ollama API: http://localhost:${OLLAMA_P}"