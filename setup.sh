#!/bin/sh
set -eu

cd "$(dirname "$0")"
umask 077

copy_if_missing() {
    if [ -e "$2" ] || [ -L "$2" ]; then
        printf 'Se conserva %s\n' "$2"
    else
        (set -C; cat "$1" > "$2")
        printf 'Creado %s\n' "$2"
    fi
}

if [ -L .env ]; then
    echo 'Se requiere un archivo .env local regular.' >&2
    exit 1
fi
copy_if_missing .env.example .env
chmod 600 .env
if ! grep -q '^SEARXNG_SECRET=.' .env; then
    secret=$(openssl rand -hex 32)
    printf '\nSEARXNG_SECRET=%s\n' "$secret" >> .env
    unset secret
fi
docker compose up -d --wait nova-ollama
for model in gemma3:4b qwen2.5-coder:1.5b nomic-embed-text; do
    if ! docker compose exec -T nova-ollama ollama show "$model" >/dev/null 2>&1; then
        docker compose exec -T nova-ollama ollama pull "$model"
    fi
done

docker compose up -d --build --wait

mkdir -p "$HOME/.continue"
template=continue/config.yaml
if [ -n "${NVIDIA_API_KEY:-}" ] || grep -q '^NVIDIA_API_KEY=.' .env; then
    template=continue/config.example.yaml
fi
copy_if_missing "$template" "$HOME/.continue/config.yaml"
printf 'Open WebUI: http://localhost:3000\n'
