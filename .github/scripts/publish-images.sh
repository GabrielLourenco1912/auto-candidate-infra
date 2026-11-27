#!/usr/bin/env bash
set -euo pipefail

: "${CODEX_PROMPT:?Defina a variável CODEX_PROMPT no GitHub.}"
: "${CODEX_AUTH_JSON:?Defina a secret CODEX_AUTH_JSON no GitHub.}"
case "$DEPLOY_ARCH" in
    amd64|arm64) ;;
    *) echo 'DEPLOY_ARCH deve ser amd64 ou arm64.' >&2; exit 1 ;;
esac

printf '%s\n' "$CODEX_PROMPT" > docker/prompt.txt
printf '%s' "$GHCR_TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
docker buildx create --driver docker-container --use >/dev/null

repository="ghcr.io/${GITHUB_REPOSITORY,,}"
for service in web backend modelo; do
    image="$repository/$service"
    dockerfile="docker/$service.Dockerfile"
    context="$service"
    build_options=()
    if [[ "$service" == modelo ]]; then
        dockerfile=docker/model.Dockerfile
        context=docker
        build_options=(--secret 'id=codex_auth,env=CODEX_AUTH_JSON')
    fi

    metadata="$RUNNER_TEMP/$service-build.json"
    docker buildx build --platform "linux/$DEPLOY_ARCH" --pull --push \
        --file "$dockerfile" --tag "$image:$GITHUB_SHA" \
        --label "org.opencontainers.image.source=$GITHUB_SERVER_URL/$GITHUB_REPOSITORY" \
        --label "org.opencontainers.image.revision=$GITHUB_SHA" \
        --metadata-file "$metadata" "${build_options[@]}" "$context"
    digest=$(jq -er '."containerimage.digest" | select(test("^sha256:[a-f0-9]{64}$"))' "$metadata")
    printf '%s_image=%s@%s\n' "$service" "$image" "$digest" >> "$GITHUB_OUTPUT"
done
