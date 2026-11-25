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
| Auxiliar | Contêiner Alpine reservado para o próximo serviço. |
| Mailpit | `http://localhost:8025` para ler os códigos enviados pelo backend. |

Para usar um SMTP externo, configure `MAIL_HOST`, `MAIL_PORT`, `MAIL_FROM` e as opções de autenticação e TLS do servidor no `.env`. Suba os serviços com `docker compose up --build --wait`. Em uma implantação HTTPS, defina `REFRESH_COOKIE_SECURE=true` e configure `CORS_ALLOWED_ORIGINS` com as origens da aplicação web.

O endpoint MCP usa a mesma entrada do backend. Configure `MCP_ALLOWED_HOSTS` com as autoridades HTTP atendidas pelo MCP em uma implantação pública. [Arquitetura do MVP](docs/arquitetura-backend.md) · [Guia do backend](backend/README.md)

## Submódulos

As URLs em `.gitmodules` são relativas ao remoto do repositório raiz. A configuração pressupõe três repositórios irmãos chamados `auto-candidate-backend`, `auto-candidate-web` e `auto-candidate-mobile`. Ajuste as URLs se os repositórios forem hospedados em outros endereços.

Com os três repositórios locais preparados, adicione a infraestrutura e registre os gitlinks no índice da raiz. Se a raiz ainda precisar de inicialização, execute `git init -b main` antes destes comandos.

```sh
git add .gitignore .gitmodules .env.example README.md compose.yaml docker backend web mobile
git submodule absorbgitdirs
git submodule status
```

Assim que os commits referenciados estiverem nos respectivos remotos, um clone com `git clone --recurse-submodules` recupera as quatro partes do projeto. Em um clone existente, execute `git submodule update --init --recursive`.
