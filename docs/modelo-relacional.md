# Modelo relacional

O perfil reúne os dados reutilizáveis para montar currículos sob demanda. Cada currículo salvo entra no histórico de arquivos, e cada vaga registrada indica exatamente um currículo desse histórico. O MVP registra as chaves de integração por conta. [Diagrama entidade-relacionamento](modelo-relacional.mmd) · [Diagrama lógico](modelo-relacional-logico.mmd)

## Domínios

- `ULID` corresponde a `VARCHAR(26)`. As colunas que formam uma chave estrangeira usam o mesmo conjunto de caracteres e a mesma collation das colunas referenciadas. [MySQL 8.4, chaves estrangeiras](https://dev.mysql.com/doc/refman/8.4/en/create-table-foreign-keys.html)
- `SCORE` corresponde a `TINYINT UNSIGNED` com `CHECK` de 0 a 100. Um valor nulo representa uma avaliação pendente. [MySQL 8.4, restrições CHECK](https://dev.mysql.com/doc/refman/8.4/en/create-table-check-constraints.html)
- `DATE` guarda uma data de calendário. `TIMESTAMP(6)` representa um instante registrado em UTC.

`PK` indica chave primária, `FK` indica chave estrangeira e `UNIQUE` indica unicidade. Na coluna **Nulo**, **Não** significa `NOT NULL`.

## Conta e credenciais

### `users`

O `USUARIO` do ER corresponde à tabela de autenticação existente. A coluna `users.ulid` é a chave primária usada nas referências das novas relações. [Esquema inicial do Flyway](../backend/src/main/resources/db/migration/V1__schema_inicial.sql)

### `api_keys`

| Coluna | Domínio | Nulo | Chave ou uso |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `user_id` | `ULID` | Não | FK para `users(ulid)` |
| `key_hash` | `VARCHAR(64)` | Não | SHA-256 hexadecimal com `UNIQUE` para autenticação |
| `created_at` | `TIMESTAMP(6)` | Não | Instante da criação |
| `revoked_at` | `TIMESTAMP(6)` | Sim | Instante da revogação. `NULL` identifica a chave ativa. |

Uma conta pode ter várias chaves no histórico. O backend permite apenas uma com `revoked_at IS NULL` e usa o índice composto `(user_id, revoked_at)` para localizá-la. Criação, revogação e rotação bloqueiam a linha da conta. Na rotação, a revogação e a inserção da nova chave são gravadas na mesma transação. [Fluxo de autenticação e rotas](arquitetura-backend.md#api-key-e-sessão-mcp)

## Perfil

### `perfil_cv`

| Coluna | Domínio | Nulo | Chave |
| --- | --- | --- | --- |
| `usuario_id` | `ULID` | Não | PK e FK para `users(ulid)` |
| `nome` | `VARCHAR(150)` | Não | |
| `email_contato` | `VARCHAR(254)` | Sim | |
| `telefone` | `VARCHAR(32)` | Sim | |
| `localizacao` | `VARCHAR(255)` | Sim | |
| `resumo_base` | `TEXT` | Sim | |

### `item_perfil`

| Coluna | Domínio | Nulo | Chave |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `perfil_usuario_id` | `ULID` | Não | FK para `perfil_cv(usuario_id)` |
| `tipo` | `VARCHAR(20)` com `CHECK` | Não | Código do enum Java `TipoItem`. Define a relação de detalhe. |

O backend valida `tipo` pelo enum `TipoItem`. Cada valor corresponde a uma estrutura de dados do perfil. O tipo é definido na criação e deve ser informado com o mesmo valor na atualização. [Enum `TipoItem`](../backend/src/main/java/dev/lourencogabriel/autocandidate/perfil/model/TipoItem.java)

- `UNIQUE (perfil_usuario_id, id)` permite referenciar o item junto com seu proprietário.
- `CHECK (tipo IN ('HABILIDADE', 'EXPERIENCIA', 'FORMACAO', 'PROJETO', 'CERTIFICACAO', 'IDIOMA'))`.
- Cada item tem um único registro de detalhe na relação que corresponde ao seu tipo. A gravação do item e do detalhe ocorre na mesma transação, com validação dessa regra pelo serviço.

## Dados reutilizáveis do currículo

Cada uma das seis relações de detalhe a seguir tem `item_perfil_id ULID NOT NULL` como PK e FK para `item_perfil(id)`. As tabelas listam os demais atributos de cada detalhe.

### `habilidade`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `nome` | `VARCHAR(150)` | Não |
| `categoria` | `VARCHAR(100)` | Sim |
| `nivel` | `VARCHAR(50)` | Sim |

### `experiencia`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `empresa` | `VARCHAR(150)` | Não |
| `cargo` | `VARCHAR(150)` | Não |
| `inicio` | `DATE` | Não |
| `fim` | `DATE` | Sim |
| `descricao` | `TEXT` | Sim |
| `realizacoes` | `TEXT` | Sim |

`CHECK (fim IS NULL OR fim >= inicio)`. Uma experiência atual tem `fim` nulo.

### `formacao`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `instituicao` | `VARCHAR(150)` | Não |
| `curso` | `VARCHAR(150)` | Não |
| `grau` | `VARCHAR(80)` | Sim |
| `inicio` | `DATE` | Sim |
| `fim` | `DATE` | Sim |

`CHECK (inicio IS NULL OR fim IS NULL OR fim >= inicio)`.

### `projeto`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `nome` | `VARCHAR(150)` | Não |
| `descricao` | `TEXT` | Sim |
| `url` | `VARCHAR(2048)` | Sim |

### `certificacao`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `nome` | `VARCHAR(150)` | Não |
| `emissor` | `VARCHAR(150)` | Não |
| `emitida_em` | `DATE` | Sim |
| `expira_em` | `DATE` | Sim |
| `url_credencial` | `VARCHAR(2048)` | Sim |

`CHECK (emitida_em IS NULL OR expira_em IS NULL OR expira_em >= emitida_em)`.

### `idioma`

| Coluna | Domínio | Nulo |
| --- | --- | --- |
| `nome` | `VARCHAR(80)` | Não |
| `nivel` | `VARCHAR(50)` | Sim |

### `experiencia_habilidade`

| Coluna | Domínio | Nulo | Chave |
| --- | --- | --- | --- |
| `experiencia_id` | `ULID` | Não | Parte da PK e FK para `experiencia(item_perfil_id)` |
| `habilidade_id` | `ULID` | Não | Parte da PK e FK para `habilidade(item_perfil_id)` |
| `perfil_usuario_id` | `ULID` | Não | Parte das duas FKs compostas |

- `PK (experiencia_id, habilidade_id)`.
- `FK (perfil_usuario_id, experiencia_id) → item_perfil(perfil_usuario_id, id)`.
- `FK (perfil_usuario_id, habilidade_id) → item_perfil(perfil_usuario_id, id)`.

As FKs para os detalhes garantem que os itens sejam uma experiência e uma habilidade. As duas FKs compostas usam o mesmo `perfil_usuario_id` para exigir que ambos pertençam ao mesmo perfil.

## Arquivos de currículo e vagas

### `curriculo`

| Coluna | Domínio | Nulo | Chave ou uso |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `perfil_usuario_id` | `ULID` | Não | FK para `perfil_cv(usuario_id)` |
| `url_arquivo` | `VARCHAR(1024)` | Não | Endereço do arquivo no armazenamento local |
| `arquivo_id` | `ULID` | Não | Identificador interno do PDF que o registro serve |
| `nome_arquivo` | `VARCHAR(255)` | Não | Nome de exibição do arquivo |
| `objetivo` | `VARCHAR(255)` | Não | Cargo ou foco do currículo |
| `descricao` | `TEXT` | Não | Resumo do conteúdo para avaliar o reúso |
| `criado_em` | `TIMESTAMP(6)` | Não | Data e hora da inclusão no histórico |

`UNIQUE (perfil_usuario_id, id)` permite que uma vaga referencie o currículo e seu proprietário na mesma chave.

O upload inicial insere o registro e grava o PDF recebido. A substituição grava o novo arquivo antes de trocar `arquivo_id` e remove o anterior após o commit. Vagas vinculadas continuam apontando para aquele ULID e passam a usar o PDF atualizado.

### `vaga`

| Coluna | Domínio | Nulo | Chave ou uso |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `usuario_id` | `ULID` | Não | FK para `users(ulid)` |
| `id_curriculo_indicado` | `ULID` | **Não** | Parte da FK composta para `curriculo` |
| `cargo` | `VARCHAR(150)` | Não | Título da vaga |
| `empresa` | `VARCHAR(150)` | Não | Empresa anunciada |
| `origem` | `VARCHAR(150)` | Sim | Nome da plataforma onde a vaga foi encontrada. `NULL` indica origem desconhecida |
| `url_origem` | `VARCHAR(2048)` | Não | Endereço do anúncio para candidatura manual |
| `publicada_em` | `DATE` | Não | Data de publicação do anúncio |
| `encerra_em` | `DATE` | Sim | Data de encerramento informada no anúncio |
| `candidatado_em` | `DATE` | Sim | Data da candidatura registrada pelo usuário. `NULL` indica ausência de registro |
| `endereco` | `VARCHAR(255)` | Sim | Localidade no formato `Cidade - UF` |
| `modalidade` | `VARCHAR(50)` com `CHECK` | Sim | Enum `ModalidadeVaga` com `PRESENCIAL`, `HIBRIDO` e `REMOTO` |
| `descricao` | `TEXT` | Não | Descrição do anúncio |
| `score_compatibilidade` | `SCORE` | Sim | Aderência ao perfil |
| `score_chance_entrevista` | `SCORE` | Sim | Estimativa de avanço para entrevista |

- `FK (usuario_id, id_curriculo_indicado) → curriculo(perfil_usuario_id, id)`. Cada vaga aponta para um currículo da mesma conta. Um currículo pode ser indicado para várias vagas.
- `CHECK (encerra_em IS NULL OR encerra_em >= publicada_em)`.
- O índice composto `(usuario_id, modalidade)` apoia o filtro de modalidade dentro da conta.
- O índice composto `(usuario_id, candidatado_em)` apoia os filtros de candidatura da conta. A migração `V2` deixa a data nula nas vagas existentes. [Migração](../backend/src/main/resources/db/migration/V2__data_candidatura_vaga.sql)
- `CHECK (score_compatibilidade BETWEEN 0 AND 100)`.
- `CHECK (score_chance_entrevista BETWEEN 0 AND 100)`.

### `vaga_requisito`

| Coluna | Domínio | Nulo | Chave ou uso |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `vaga_id` | `ULID` | Não | FK para `vaga(id)` com exclusão em cascata |
| `posicao` | `INTEGER` | Não | Ordem na lista, a partir de zero |
| `descricao` | `TEXT` | Não | Texto de um requisito |

Uma vaga pode ter zero ou mais requisitos. O índice `(vaga_id, posicao)` apoia a leitura da lista ordenada. As operações de leitura e gravação usam a titularidade da vaga.

## Registro em lote

O modelo pesquisa anúncios, estima a compatibilidade com o perfil e a chance de entrevista e compara as oportunidades com os currículos salvos. A ferramenta MCP registra o lote em uma transação. Cada vaga guarda a plataforma de origem, seus requisitos, scores, datas e o ULID obrigatório do currículo indicado. O usuário prossegue com a candidatura pela URL do anúncio e registra a data em `candidatado_em` após o envio.
