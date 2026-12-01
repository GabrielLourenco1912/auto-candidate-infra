# Auto Candidate

O repositório raiz gerencia o ambiente com Docker Compose. O código das aplicações fica nos submódulos `backend` (Spring Boot), `web` (Next.js) e `mobile` (Flutter).

## Ambiente local

1. Copie `.env.example` para `.env`.
2. Preencha `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD` e `JWT_SECRET` com valores distintos. Para gerar cada valor, execute `openssl rand -hex 32`.
3. Suba os serviços com o SMTP de desenvolvimento.

   ```sh
   docker compose --profile mail up --build --wait
   ```

| Serviço | Endereço ou função |
| --- | --- |
| Web | `http://localhost:3000` |
| Backend | `http://localhost:8080`. Consulte `GET /health/ready` para verificar a conexão com o banco. |
| MySQL | `mysql:3306` na rede do Compose, com dados no volume `mysql-data`. |
| Currículos | PDFs no volume `curriculos-data`, com download pela API. |
| Modelo | Codex CLI agendado a cada três horas. Arquivos em `/workspace`, no volume `modelo-workspace`. |
| Mailpit | `http://localhost:8025` para ler os códigos enviados pelo backend. |

Para usar um SMTP externo, configure `MAIL_HOST`, `MAIL_PORT`, `MAIL_FROM` e as opções de autenticação e TLS do servidor no `.env`. Suba os serviços com `docker compose up --build --wait`. Em uma implantação HTTPS, defina `REFRESH_COOKIE_SECURE=true` e configure `CORS_ALLOWED_ORIGINS` com as origens da aplicação web.

O endpoint MCP usa a mesma entrada do backend. Configure `MCP_ALLOWED_HOSTS` com as autoridades HTTP atendidas pelo MCP em uma implantação pública. [Arquitetura do MVP](docs/arquitetura-backend.md) · [Guia do backend](backend/README.md)

O app Prumo registra a data das candidaturas confirmadas pelo usuário e reúne os indicadores da conta na aba **Início**. A migração `V2` do Flyway acrescenta `candidatado_em` na inicialização do backend. [Guia do app mobile](mobile/README.md) · [Contrato REST e MCP de vagas](backend/README.md#vagas)

## Modelo

O Supercronic dispara o Codex às 00h, 03h, 06h e assim por diante, no fuso do contêiner. O modelo roda como usuário `node` (UID 1000) e usa o isolamento do Docker para executar comandos. O sistema de arquivos da imagem é somente leitura. O workspace, os temporários e o diretório de estado do Codex permitem escrita. Para gerar e conferir PDFs no workspace, a imagem inclui Python, ReportLab, fontes DejaVu e ferramentas do Poppler.

A imagem inclui as skills de `docker/skills/`. Para adicionar uma skill, coloque a pasta dela com seu `SKILL.md` em `docker/skills/` e reconstrua a imagem. Para usar a skill de currículos, mencione `$tech-resume-optimizer` em `docker/prompt.txt` no ambiente local ou na variável `CODEX_PROMPT` do GitHub Actions antes de construir a imagem.

Para habilitar o modelo localmente, crie `docker/prompt.txt`, exporte `MCP_API_KEY` com a chave ativa de uma conta do backend e importe o `auth.json` do seu login do Codex.

```sh
docker compose build modelo
jq -nc --rawfile authJson "${CODEX_HOME:-$HOME/.codex}/auth.json" \
  '{authJson: $authJson, mcpApiKey: env.MCP_API_KEY}' |
  docker compose run --rm --no-deps -T modelo modelo-configurar
docker compose up -d --wait modelo
```

Sem prompt ou API key do backend, o modelo pula a execução. O cliente usa `http://backend:8080/mcp` na rede do Compose e troca a API key por um JWT no backend. Para verificar o login, rodar o prompt agora ou consultar a última execução, use os comandos abaixo.

```sh
docker compose exec modelo codex login status
docker compose exec modelo modelo-exec
docker compose exec modelo cat /home/node/.codex/ultima-execucao.log
```

## Deploy por GitHub Actions

Um push em `main` verifica os três submódulos antes de publicar as imagens de `web`, `backend` e `modelo` em `ghcr.io/<owner>/<repo>/<serviço>` com a tag do commit. O workflow envia o `compose.yaml` deste repositório via SSH e usa os digests do build no host. O host executa `docker compose pull` e `docker compose up --no-build`, sem precisar de Git ou dos submódulos.

Cadastre os valores em **Settings → Secrets and variables → Actions** do repositório raiz.

| Variável | Valor |
| --- | --- |
| `CODEX_PROMPT` | Conteúdo de `prompt.txt`. O texto fica dentro da imagem do modelo. |
| `DEPLOY_HOST` | DNS ou IP do host Linux acessível pelo runner. |
| `DEPLOY_USER` | Usuário SSH com acesso ao Docker e ao diretório de deploy. |
| `DEPLOY_PATH` | Caminho absoluto no host, como `/srv/auto-candidate`. |
| `DEPLOY_KNOWN_HOSTS` | Linha verificada de `known_hosts` do host. Para porta personalizada, use o formato `[host]:porta`. |
| `DEPLOY_PORT` | Porta SSH. O padrão é `22`. |
| `DEPLOY_ARCH` | Arquitetura do host. O padrão é `amd64`, com suporte a `arm64`. |

| Secret | Valor |
| --- | --- |
| `CODEX_AUTH_JSON` | Conteúdo integral do `auth.json` de um login dedicado ao modelo. O BuildKit valida o formato com uma montagem temporária. O deploy grava as credenciais no volume `modelo-codex`, que preserva o token renovado enquanto a secret de origem continuar igual. |
| `MCP_API_KEY` | `data.apiKey` gerada por `POST /api/api-keys` no backend implantado. No primeiro deploy, deixe vazia se a conta ainda não existir. Após criar a chave, configure a secret e execute o workflow novamente. |
| `DEPLOY_ENV` | Conteúdo do `.env` do host baseado em `.env.example`, incluindo `MYSQL_PASSWORD`, `MYSQL_ROOT_PASSWORD` e `JWT_SECRET`. Preserve valores do banco e `COMPOSE_PROJECT_NAME` se já houver uma implantação. |
| `DEPLOY_SSH_KEY` | Chave SSH privada para autenticação não interativa. Instale a chave pública correspondente no host. |
| `SUBMODULES_TOKEN` | Necessária se algum submódulo for privado. Use um token com acesso de leitura ao repositório raiz e aos submódulos privados. |

O host precisa de Docker Engine e do plugin Docker Compose v2 instalado no sistema. O workflow usa o `GITHUB_TOKEN` para publicar e para autenticar o pull por SSH. Se os pacotes GHCR já existirem, dê ao repositório acesso a eles em **Manage Actions access**. O deploy atualiza o `compose.yaml` e o `.env` em `DEPLOY_PATH`. Os bancos, PDFs e credenciais persistem em volumes do Compose. O Compose publica as portas de web e backend em `127.0.0.1` no host, onde um proxy reverso pode acessá-las.

## Submódulos

As URLs em `.gitmodules` são relativas ao remoto do repositório raiz. A configuração pressupõe três repositórios irmãos chamados `auto-candidate-backend`, `auto-candidate-web` e `auto-candidate-mobile`. Ajuste as URLs se os repositórios forem hospedados em outros endereços.

Com os três repositórios locais preparados, adicione a infraestrutura e registre os gitlinks no índice da raiz. Se a raiz ainda precisar de inicialização, execute `git init -b main` antes destes comandos.

```sh
git add .gitignore .gitmodules .env.example README.md compose.yaml docker backend web mobile
git submodule absorbgitdirs
git submodule status
```

Assim que os commits referenciados estiverem nos respectivos remotos, um clone com `git clone --recurse-submodules` recupera as quatro partes do projeto. Em um clone existente, execute `git submodule update --init --recursive`.
