#!/usr/bin/env bash
set -euo pipefail

: "${DEPLOY_HOST:?Defina vars.DEPLOY_HOST.}"
: "${DEPLOY_USER:?Defina vars.DEPLOY_USER.}"
: "${DEPLOY_PATH:?Defina vars.DEPLOY_PATH.}"
: "${DEPLOY_KNOWN_HOSTS:?Defina vars.DEPLOY_KNOWN_HOSTS.}"
: "${DEPLOY_SSH_KEY:?Defina secrets.DEPLOY_SSH_KEY.}"
: "${DEPLOY_ENV:?Defina secrets.DEPLOY_ENV com o conteúdo do .env.}"
: "${CODEX_AUTH_JSON:?Defina secrets.CODEX_AUTH_JSON.}"
: "${WEB_IMAGE:?O build precisa publicar a imagem web.}"
: "${BACKEND_IMAGE:?O build precisa publicar a imagem backend.}"
: "${MODELO_IMAGE:?O build precisa publicar a imagem modelo.}"
if [[ "$DEPLOY_PATH" != /* || "$DEPLOY_PATH" == / || "$DEPLOY_PATH" == *$'\n'* ]]; then
    echo 'DEPLOY_PATH deve ser o caminho absoluto do diretório da aplicação no host.' >&2
    exit 1
fi

umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
bundle="$work/bundle"
mkdir "$bundle"

printf '%s\n' "$DEPLOY_SSH_KEY" > "$work/ssh-key"
printf '%s\n' "$DEPLOY_KNOWN_HOSTS" > "$work/known_hosts"
printf '%s\n' "$DEPLOY_PATH" > "$bundle/deploy-path"
printf '%s\n' "$GITHUB_ACTOR" > "$bundle/ghcr-user"
printf '%s' "$GHCR_TOKEN" > "$bundle/ghcr-token"
{
    printf '%s\n' "$DEPLOY_ENV"
    printf 'WEB_IMAGE=%s\nBACKEND_IMAGE=%s\nMODELO_IMAGE=%s\n' "$WEB_IMAGE" "$BACKEND_IMAGE" "$MODELO_IMAGE"
} > "$bundle/runtime.env"
jq -nc '{authJson: env.CODEX_AUTH_JSON, mcpApiKey: (env.MCP_API_KEY // "")}' > "$bundle/modelo.json"
cp compose.yaml .github/scripts/deploy-host.sh "$bundle/"

bootstrap=$(cat <<'REMOTE'
set -eu
umask 077
bundle=$(mktemp -d)
trap 'rm -rf -- "$bundle"' EXIT
tar -xf - -C "$bundle"
bash "$bundle/deploy-host.sh"
REMOTE
)

tar -cf - -C "$bundle" . | ssh -T -F /dev/null \
    -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes \
    -o GlobalKnownHostsFile=/dev/null -o ConnectTimeout=10 \
    -o "UserKnownHostsFile=$work/known_hosts" \
    -i "$work/ssh-key" -p "$DEPLOY_PORT" -l "$DEPLOY_USER" \
    -- "$DEPLOY_HOST" "$bootstrap"
