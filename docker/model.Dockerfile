# syntax=docker/dockerfile:1
FROM golang:1.26-bookworm AS cron-build
RUN CGO_ENABLED=0 GOBIN=/out go install github.com/aptible/supercronic@v0.2.40

FROM node:24-bookworm-slim

ENV CODEX_HOME=/home/node/.codex \
    XDG_CACHE_HOME=/tmp/cache

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates curl fonts-dejavu-core git jq poppler-utils python3-reportlab ripgrep util-linux \
    && rm -rf /var/lib/apt/lists/*

RUN npm install --global --no-audit --no-fund @openai/codex@0.172.0 \
    && install -d -o node -g node -m 0700 "$CODEX_HOME" /workspace \
    && install -d -m 0755 /etc/codex

COPY --from=cron-build --chmod=0755 /out/supercronic /usr/local/bin/supercronic
COPY --chmod=0644 modelo/config.toml modelo/crontab /etc/codex/
COPY --chmod=u=rwX,go=rX skills/ /etc/codex/skills/
COPY --chmod=0755 modelo/modelo-exec modelo/modelo-configurar modelo/modelo-mcp-headers modelo/modelo-validar-auth /usr/local/bin/
RUN --mount=type=bind,target=/build-context \
    if [ -f /build-context/prompt.txt ]; then \
        install -m 0644 /build-context/prompt.txt /etc/codex/prompt.txt; \
    fi

WORKDIR /workspace
USER node

RUN --mount=type=secret,id=codex_auth,target=/run/secrets/auth.json,uid=1000 \
    if [ -f /run/secrets/auth.json ]; then \
        modelo-validar-auth /run/secrets/auth.json; \
    fi

CMD ["supercronic", "/etc/codex/crontab"]
