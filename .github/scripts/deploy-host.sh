#!/usr/bin/env bash
set -euo pipefail
umask 077

bundle=$(dirname -- "${BASH_SOURCE[0]}")
deploy_path=$(cat -- "$bundle/deploy-path")
mkdir -p -- "$deploy_path"

# Isole o login temporário do GHCR da configuração Docker permanente do host.
export DOCKER_CONFIG="$bundle/docker-config"
mkdir "$DOCKER_CONFIG"
printf '%s\n' '{"auths":{"ghcr.io":{}}}' > "$DOCKER_CONFIG/config.json"
unset WEB_IMAGE BACKEND_IMAGE MODELO_IMAGE
compose=(docker compose --project-directory "$deploy_path" --env-file "$bundle/runtime.env" -f "$bundle/compose.yaml")

"${compose[@]}" config --quiet
docker login ghcr.io --username "$(cat "$bundle/ghcr-user")" --password-stdin < "$bundle/ghcr-token"
"${compose[@]}" pull --policy always
"${compose[@]}" run --rm --no-deps --pull never -T modelo modelo-configurar < "$bundle/modelo.json"

stage=$(mktemp -d "$deploy_path/.deploy.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
install -m 0644 "$bundle/compose.yaml" "$stage/compose.yaml"
install -m 0600 "$bundle/runtime.env" "$stage/.env"
mv -fT "$stage/compose.yaml" "$deploy_path/compose.yaml"
mv -fT "$stage/.env" "$deploy_path/.env"

live_compose=(docker compose --project-directory "$deploy_path" --env-file "$deploy_path/.env" -f "$deploy_path/compose.yaml")
if ! "${live_compose[@]}" up -d --no-build --pull never --wait --wait-timeout 180; then
    "${live_compose[@]}" ps
    exit 1
fi
