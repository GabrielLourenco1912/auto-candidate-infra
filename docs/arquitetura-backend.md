# Arquitetura do backend para o MVP

O MVP reúne a API REST e o endpoint MCP no mesmo backend Spring Boot. Ambos usam o JWT da conta e chamam os mesmos serviços. O MySQL guarda os dados, o Flyway aplica as migrações e o JPA valida o esquema com `ddl-auto: validate`. Os PDFs ficam em um volume local. [Fluxograma](fluxograma-backend.mmd) · [Casos de uso](diagrama-casos-de-uso.mmd) · [Modelo relacional](modelo-relacional.md)

## API Key e sessão MCP

O usuário entra pelo fluxo atual de senha e código por e-mail. Com o JWT da sessão, pode gerenciar a API Key da sua conta. A relação `users` → `api_keys` guarda o histórico de chaves. Uma chave está ativa quando `revoked_at IS NULL`.

| Rota | Operação | Resposta |
| --- | --- | --- |
| `POST /api/api-keys` | Criar uma chave para o usuário do JWT. | `201` com `data.apiKey`. Se já houver uma chave ativa, `409`. |
| `DELETE /api/api-keys/active` | Revogar a chave ativa da própria conta. | `204`. |
| `POST /api/api-keys/rotate` | Revogar a chave ativa e gerar outra na mesma transação. | `200` com `data.apiKey`. Sem chave ativa, `409`. |
| `POST /api/auth/api-key` | Receber `apiKey` em JSON e autenticar o host da integração. | `200` com `data.token` e `data.expiresAt`. Chave inválida ou revogada recebe `401`. |

1. **Criação.** O backend bloqueia o registro da conta durante a transação e verifica se há chave ativa. Gera 32 bytes aleatórios com `SecureRandom` e codifica em Base64URL sem padding. Calcula o SHA-256 dessa representação em UTF-8 e consulta se o hash já existe antes de persistir. Uma colisão na consulta ou na inserção exige gerar outro valor. O banco persiste o hash hexadecimal com `UNIQUE (key_hash)`. Revogar e rotacionar usam o mesmo bloqueio da conta.
2. **Entrega.** O valor original é retornado uma única vez, na criação ou rotação, via HTTPS e com `Cache-Control: no-store`. O host guarda a chave como segredo. O backend persiste a representação por hash e evita registrar a chave nos logs.
3. **Troca.** O host envia `{"apiKey":"…"}` ao endpoint de autenticação. O backend calcula o hash, localiza a conta e, sob o mesmo bloqueio, confere se ela está apta e se a chave continua ativa antes de emitir o JWT. A emissão reaproveita o emissor, a assinatura, o `sub`, o `token_version` e a validade padrão de **15 minutos** usados pelos demais clientes. O host renova o acesso repetindo a troca com a mesma chave ativa.
4. **Revogação.** Revogar ou rotacionar impede novas emissões com a chave anterior. Os JWTs já emitidos seguem sua expiração e as regras atuais de invalidação da conta.

A geração aleatória, o SHA-256 e a busca por hash reaproveitam o mecanismo dos refresh tokens. O serviço da API Key também consulta colisões antes da inserção. [Serviço de tokens](../backend/src/main/java/dev/lourencogabriel/autocandidate/auth/service/TokenService.java) · [Serviço de API Key](../backend/src/main/java/dev/lourencogabriel/autocandidate/auth/service/ApiKeyService.java)

## Autorização compartilhada

As rotas REST protegidas e `POST /mcp` recebem `Authorization: Bearer <jwt>`. O backend verifica a assinatura, o emissor, a expiração e o estado da conta. O `sub` validado define o titular de cada leitura, criação, atualização e remoção, inclusive na gestão da chave. IDs enviados pela API ou nas chamadas MCP selecionam registros dentro dessa conta. A regra usa apenas a titularidade do recurso, sem escopos específicos no JWT.

Em `POST /mcp`, o host usa `server/discover` para conhecer o servidor, `tools/list` para listar o catálogo e `tools/call` para executar ferramentas. São métodos JSON-RPC do mesmo endpoint Streamable HTTP. O host faz a troca da API Key antes de consultar o catálogo. Escopos podem ser acrescentados se surgirem permissões mais granulares, preservando a troca de chave por JWT.

## Rotas existentes de entrada

| Rota | Uso |
| --- | --- |
| `GET /health`, `GET /health/ready` | Saúde do processo e prontidão do banco. |
| `POST /api/auth/register`, `POST /api/auth/login`, `POST /api/auth/challenge/verify` | Cadastro, login e confirmação por código. |
| `POST /api/auth/refresh`, `POST /api/auth/logout` | Renovação e logout dos clientes web e mobile. |
| `POST /api/auth/forgot-password`, `POST /api/auth/reset-password` | Recuperação de senha. |

## Rotas de recursos e ferramentas do MCP

| Rota REST | Ferramentas MCP equivalentes | Operação |
| --- | --- | --- |
| `GET`, `PUT /api/users/{id}` | `conta_obter`, `conta_atualizar` | Consultar a conta ou atualizar o nome. A rota aceita `me`. |
| `GET`, `PUT`, `DELETE /api/perfil-cv` | `perfil_obter`, `perfil_salvar`, `perfil_excluir` | Consultar, criar, atualizar ou remover o perfil. |
| `GET`, `POST /api/perfil-cv/itens` | `itens_perfil_listar`, `item_perfil_criar` | Listar ou cadastrar habilidades, experiências, formações, projetos, certificações e idiomas. |
| `GET`, `PUT`, `DELETE /api/perfil-cv/itens/{id}` | `item_perfil_obter`, `item_perfil_atualizar`, `item_perfil_excluir` | Consultar, editar ou remover um item. |
| `GET`, `PUT /api/perfil-cv/experiencias/{id}/habilidades` | `experiencia_habilidades_listar`, `experiencia_habilidades_substituir` | Consultar ou substituir habilidades associadas a uma experiência. |
| `GET`, `POST /api/curriculos` | `curriculos_listar`, `curriculo_criar` | Consultar o histórico ou criar um currículo enviando seu PDF pronto. |
| `GET`, `PATCH`, `DELETE /api/curriculos/{id}` | `curriculo_obter`, `curriculo_atualizar`, `curriculo_excluir` | Consultar, editar metadados, substituir o PDF ou excluir o registro. |
| `GET /api/curriculos/{id}/arquivo` | `curriculo_baixar` | Obter o PDF após validar a titularidade. |
| `GET`, `POST /api/vagas` | `vagas_listar`, `vaga_registrar` | Listar vagas com filtros ou registrar um lote com currículo indicado em cada vaga. |
| `GET /api/vagas/resumo` | `vagas_resumo` | Consultar os indicadores de vagas e candidaturas da conta. |
| `GET`, `PATCH`, `DELETE /api/vagas/{id}` | `vaga_obter`, `vaga_atualizar`, `vaga_excluir` | Consultar, editar ou remover uma vaga salva. A edição inclui a data de candidatura. |

### Enviar currículo

O modelo produz o PDF antes da chamada. Via MCP, `curriculo_criar` recebe `nome_arquivo` terminado em `.pdf`, `objetivo`, `descricao`, `pdf_base64` e `chave_idempotencia`. Use Base64 padrão com os bytes do arquivo. O backend aceita PDFs de até 5 MiB, valida o arquivo e grava os bytes recebidos. A resposta traz `structuredContent.id` e `structuredContent.url_arquivo`. O campo `id_curriculo_indicado` recebe esse ID ao registrar a vaga.

Via REST, `POST /api/curriculos` recebe `multipart/form-data` com a parte `metadados` em `application/json` e a parte `arquivo` com o PDF. Os metadados contêm `nome_arquivo`, `objetivo` e `descricao`. Um perfil cadastrado é necessário para vincular o currículo à conta.

Use `curriculo_atualizar` com `pdf_base64` opcional para substituir o PDF. No REST, `PATCH /api/curriculos/{id}` aceita JSON para editar apenas os metadados. Para substituir o PDF, envie multipart com `arquivo` e inclua `metadados` se houver alterações. O ULID do currículo e sua URL de download permanecem válidos.

### Tipos de item no catálogo MCP

O catálogo retornado por `tools/list` explicita `tipo` na descrição e no `inputSchema` das ferramentas. O campo usa os códigos do enum `TipoItem` do backend, em maiúsculas e sem acentos. O trecho abaixo define essa propriedade.

```json
{
  "type": "string",
  "enum": ["HABILIDADE", "EXPERIENCIA", "FORMACAO", "PROJETO", "CERTIFICACAO", "IDIOMA"],
  "description": "Use HABILIDADE para competências, EXPERIENCIA para atuação profissional, FORMACAO para estudos, PROJETO para projetos, CERTIFICACAO para credenciais e IDIOMA para idiomas."
}
```

- `itens_perfil_listar` aceita `tipo` como filtro opcional. Omitir o filtro lista todos os tipos.
- `item_perfil_criar` e `item_perfil_atualizar` exigem `tipo` e descrevem a estrutura de `dados` para cada valor. Por exemplo, `{"tipo":"HABILIDADE","dados":{"nome":"Java"}}` cria uma habilidade. Na atualização, use o tipo do item retornado pela consulta.

### Lotes e filtros de vagas

`POST /api/vagas` recebe um array JSON com uma ou mais vagas e retorna `201` com a lista em `data`, na ordem recebida. A ferramenta `vaga_registrar` recebe o array no argumento `vagas`, junto de uma `chave_idempotencia` para todo o lote. O resultado MCP devolve a lista em `structuredContent.vagas`. O backend valida o lote e grava todas as vagas na mesma transação.

Informe em `origem` o nome da plataforma onde o anúncio foi encontrado, como `Gupy` ou `LinkedIn`. O campo aceita até 150 caracteres em uma linha. `url_origem` guarda o link obrigatório do anúncio. A plataforma aparece nas respostas quando preenchida. Se a origem for desconhecida, omita o campo e preencha depois pelo `PATCH /api/vagas/{id}` ou por `vaga_atualizar`.

Cada vaga aceita `requisitos` como uma lista ordenada de textos. O `PATCH` substitui a lista quando esse campo é enviado. Uma lista vazia remove os requisitos. Para `endereco`, a descrição do MCP orienta `Cidade - UF`, como `São Paulo - SP`. O endereço é opcional, inclusive para vagas remotas. `modalidade` aceita `PRESENCIAL`, `HIBRIDO` ou `REMOTO` para home office.

Use `origem`, `endereco` e `modalidade` como parâmetros de `GET /api/vagas` ou no objeto `filtros` de `vagas_listar`. Os filtros podem ser combinados. Para `origem` e `endereco`, use o nome completo da plataforma e a localidade completa, respectivamente. Ambas as comparações ignoram diferenças entre maiúsculas e minúsculas.

Após realizar a candidatura, o usuário pode registrar a data em `candidatado_em` no formato `AAAA-MM-DD`. `PATCH /api/vagas/{id}` e `vaga_atualizar` preservam a data quando o campo é omitido e removem o registro quando ele é `null`. O filtro `candidatada` seleciona vagas com ou sem data, e `candidatado_desde` e `candidatado_ate` delimitam o período. O backend aplica a ordenação decrescente por publicação ou compatibilidade antes da paginação.

O app consulta `GET /api/vagas/resumo` para montar a aba **Início**. O backend calcula os totais, a atividade dos últimos sete dias, as vagas abertas sem candidatura e a compatibilidade média em uma consulta restrita à conta. A ferramenta `vagas_resumo` usa a mesma consulta. [Campos e exemplos](../backend/README.md#vagas)

## Papel do modelo e do backend

- **Perfil.** O modelo lê os dados profissionais, identifica lacunas e sugere melhorias. As alterações são executadas com as ferramentas de perfil. Se houver currículos associados, a exclusão do perfil retorna `409`. Quando permitida, remove o perfil, seus itens e vínculos na mesma operação.
- **Currículos.** O modelo examina objetivo, descrição e, quando útil, o PDF salvo. Pode recomendar o reúso ou elaborar um PDF e enviá-lo por `tools/call`. A criação devolve um novo ULID. Na substituição, vagas vinculadas passam a usar o arquivo recebido para o mesmo currículo. Excluir um currículo indicado retorna `409` até a vaga indicar outro currículo ou ser excluída.
- **Vagas.** O modelo pesquisa nas fontes disponíveis no host, classifica e prioriza os anúncios. Estima a compatibilidade com o perfil e a chance de entrevista de 0 a 100. O backend recebe as vagas selecionadas via MCP e valida os requisitos, os scores, a publicação, o encerramento opcional e o `id_curriculo_indicado` obrigatório da mesma conta.

`curriculo_criar` e `vaga_registrar` usam `chave_idempotencia` para tratar reenvios. Repetir a criação com os mesmos metadados e bytes devolve o registro original. A mesma chave com outro PDF ou outros metadados retorna `409`.

## Caso de uso · selecionar uma vaga Java

1. O usuário entra no aplicativo, cria a API Key e configura o host do modelo. O host troca a chave por um JWT e chama `tools/list`.
2. O modelo consulta o perfil, pesquisa anúncios nas suas fontes e calcula os scores. Quando precisa refinar o perfil, sugere ajustes e aplica os dados confirmados por meio das ferramentas de perfil.
3. O modelo consulta `curriculos_listar` e escolhe entre reutilizar um arquivo ou produzir um PDF. Para um novo currículo, envia o arquivo pronto com `curriculo_criar`. Para substituir o PDF de um currículo salvo, usa `curriculo_atualizar`. Em seguida, registra as vagas selecionadas em um lote com a plataforma de origem, requisitos, datas, scores e currículo indicado por vaga.
4. No aplicativo, o usuário consulta as vagas, baixa o PDF e se candidata pelo anúncio original. Depois, registra a data no detalhe da vaga e acompanha os indicadores na aba **Início**.
