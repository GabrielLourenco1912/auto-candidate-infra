# Arquitetura do backend

O backend reúne a API REST, o servidor OAuth do Spring Security e o adaptador MCP no Spring Boot. REST e MCP chamam os mesmos serviços de perfil, currículos e vagas. O Flyway migra o esquema MySQL, e o JPA valida os mapeamentos com `ddl-auto: validate`. Os PDFs ficam em um volume local e são servidos por uma rota autenticada. [Fluxograma](fluxograma-backend.mmd) · [Casos de uso](diagrama-casos-de-uso.mmd) · [Modelo relacional](modelo-relacional.md)

## Autenticação e autorização

- **REST.** Next.js e Flutter usam o fluxo atual de senha, código por e-mail e JWT. O backend obtém o ULID da conta do `sub` validado. Leituras e gravações usam esse titular nas consultas e nas chaves compostas. Um ID enviado no corpo ou na URL identifica o registro, enquanto o token determina a conta que pode acessá-lo. [Autenticação existente](../backend/README.md)
- **Identidade do MCP.** Cadastre um único `client_id` confidencial para o host que executa o modelo aprovado. O host guarda a chave privada do certificado e os tokens, e restringe a execução ao modelo configurado. O backend verifica a identidade do host por mTLS. Cada conta pode autorizar um vínculo ativo com os escopos aprovados no navegador. [Autorização MCP](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization) · [OAuth com mTLS](https://www.rfc-editor.org/rfc/rfc8705.html)
- **Consentimento.** Use Authorization Code com PKCE S256, `redirect_uri` cadastrada e validação de `state` e `iss` no retorno ao host. A sessão web do OAuth reaproveita a validação de senha e código por e-mail, com cookie seguro e proteção CSRF. O host troca o código por tokens autenticando-se por `tls_client_auth`. O parâmetro `resource` no consentimento e na troca de tokens identifica a URL canônica de `/mcp`. [Autorização MCP](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization) · [Práticas atuais de OAuth](https://www.rfc-editor.org/rfc/rfc9700.html)
- **Cada chamada MCP.** O JWT de acesso dura 10 minutos e usa chave de assinatura própria. Ele carrega o ULID do usuário no `sub`, a URL de `/mcp` no `aud` e a impressão do certificado em `cnf.x5t#S256`. O backend valida a assinatura, o emissor, o recurso, a validade, o `client_id` e a correspondência com o certificado da conexão. Confere ainda o estado da conta, do token e da concessão antes de aplicar o escopo da ferramenta. A renovação exige mTLS e gira o refresh token. Revogar o vínculo pelo REST encerra o acesso e a renovação. [Spring Security, tokens vinculados a certificado](https://docs.spring.io/spring-security/reference/7.0/servlet/oauth2/authorization-server/configuration-model.html)

As entradas `api` e `mcp` levam à mesma aplicação. `api` serve REST e o fluxo de navegador em HTTPS. `mcp` exige o certificado do cliente cadastrado e atende as chamadas entre servidores. O metadata OAuth anuncia os aliases mTLS de token e revogação. Com um proxy na frente, o listener `mcp` recebe passagem de TLS para ler o certificado da conexão. Adicione `docker/compose.mcp.yaml` ao Compose para ativar a integração. [Guia de configuração](../backend/README.md) · [Aliases mTLS e terminação TLS](https://www.rfc-editor.org/rfc/rfc8705.html)

## Endpoints REST na entrada `api`

| Rota | Uso |
| --- | --- |
| `GET /health`, `GET /health/ready` | Saúde do processo e prontidão do banco. |
| `POST /api/auth/register`, `POST /api/auth/login`, `POST /api/auth/challenge/verify` | Cadastro, login e confirmação por e-mail. |
| `POST /api/auth/refresh`, `POST /api/auth/logout` | Renovar e encerrar a sessão REST. |
| `POST /api/auth/forgot-password`, `POST /api/auth/reset-password` | Recuperar a senha. |
| `GET, PUT /api/users/{id}` | Consultar e atualizar o nome da própria conta. Aceita `me` como ID. |
| `GET, PUT /api/perfil-cv` | Consultar, criar ou atualizar o perfil da conta. |
| `GET, POST /api/perfil-cv/itens` | Listar e criar itens do perfil por tipo. |
| `GET, PUT, DELETE /api/perfil-cv/itens/{id}` | Consultar, editar e excluir um item. |
| `GET, PUT /api/perfil-cv/experiencias/{id}/habilidades` | Consultar e substituir as habilidades ligadas à experiência. |
| `GET, POST /api/curriculos` | Listar o histórico e gerar um PDF com dados do próprio perfil. |
| `GET, PATCH, DELETE /api/curriculos/{id}` | Consultar, editar metadados ou excluir um currículo. |
| `GET /api/curriculos/{id}/arquivo` | Baixar o PDF após verificar a titularidade. |
| `GET /api/vagas/busca` | Pesquisar anúncios nos conectores configurados. |
| `GET, POST /api/vagas` | Listar vagas da conta e registrar uma vaga com currículo indicado. |
| `GET, PATCH, DELETE /api/vagas/{id}` | Consultar, atualizar e excluir uma vaga da conta. |
| `GET, DELETE /api/integracao-mcp` | Consultar escopos concedidos e revogar o vínculo MCP da conta. |

A listagem de vagas pode filtrar por publicação, encerramento e scores. O backend gera a chave do arquivo e registra os metadados após gravar o PDF no volume. Excluir um currículo indicado por uma vaga retorna `409` até a indicação ser substituída.

## Endpoints OAuth e MCP

| Entrada | Rota | Uso |
| --- | --- | --- |
| `api` | `GET /.well-known/oauth-authorization-server` | Metadata do emissor, PKCE e aliases mTLS. |
| `api` | `GET /oauth2/jwks` | Chaves públicas do emissor OAuth. |
| `api` | `GET, POST /oauth2/authorize` | Iniciar a autorização e receber a decisão de consentimento. |
| `api` | `GET, POST /oauth2/login` | Exibir login e validar credenciais da conta. |
| `api` | `POST /oauth2/login/verify` | Confirmar o código e abrir a sessão web do OAuth. |
| `api` | `GET /oauth2/consent` | Mostrar o cliente cadastrado e os escopos solicitados. |
| `mcp` | `GET /.well-known/oauth-protected-resource/mcp` | Informar a URL do recurso e seu emissor. |
| `mcp` | `POST /oauth2/token` | Trocar código ou refresh token com mTLS. |
| `mcp` | `POST /oauth2/revoke` | Revogar token do cliente autenticado. |
| `mcp` | `POST /mcp` | JSON-RPC por Streamable HTTP, revisão `2026-07-28`. |

`POST /mcp` recebe `server/discover`, `tools/list` e `tools/call` com `Authorization: Bearer`. Cada requisição leva os metadados da revisão MCP e o servidor valida o `Origin` quando presente. Um token ausente ou inválido recebe `401` com o desafio que aponta para o metadata do recurso. Escopo insuficiente recebe `403`. [Transporte Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http) · [Autorização MCP](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization)

| Ferramenta MCP | Escopo | Uso |
| --- | --- | --- |
| `perfil_obter` | `perfil:ler` | Ler o contexto profissional e os IDs dos itens do perfil. |
| `vagas_buscar` | `vaga:buscar` | Pesquisar anúncios nas fontes configuradas com filtros estruturados. |
| `vagas_listar` | `vaga:ler` | Consultar as vagas salvas da conta. |
| `curriculos_listar` | `curriculo:ler` | Ler ID, objetivo e descrição para decidir sobre reúso. |
| `curriculo_gerar` | `curriculo:gerar` | Gerar PDF usando itens validados do perfil e retornar seu ID. |
| `vaga_registrar` | `vaga:registrar` | Gravar anúncio, datas, scores e currículo indicado da conta. |

O catálogo mostra ferramentas compatíveis com os escopos concedidos. Cada execução também valida escopo, argumentos e propriedade dos registros. A busca usa conectores configurados no servidor. Geração e registro recebem uma chave de idempotência por conta e operação para tratar reenvios. A auditoria registra a conta, o cliente, a operação e o resultado.

## Caso de uso · selecionar uma vaga Java

1. O host abre a autorização OAuth. O usuário confirma a identidade e os escopos de busca, leitura e registro. O host recebe os tokens pela conexão mTLS.
2. O modelo usa `perfil_obter` e `vagas_buscar`, compara os requisitos do anúncio com o perfil e estima os dois scores de 0 a 100.
3. Com `curriculos_listar`, o modelo escolhe um PDF salvo. Se precisar de uma nova composição e tiver o escopo concedido, usa `curriculo_gerar`. Em seguida, `vaga_registrar` grava `id_curriculo_indicado`, `publicada_em`, o encerramento quando informado e os scores.
4. No aplicativo, o usuário consulta `GET /api/vagas`, baixa o PDF em `GET /api/curriculos/{id}/arquivo` e se candidata na URL do anúncio.
