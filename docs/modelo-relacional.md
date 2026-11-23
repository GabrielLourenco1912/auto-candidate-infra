# Modelo relacional

O perfil reúne os dados reutilizáveis para montar currículos sob demanda. Cada documento salvo entra no histórico de arquivos, e cada vaga registrada indica exatamente um currículo desse histórico. [Diagrama entidade-relacionamento](modelo-relacional.mmd)

## Domínios

- `ULID` corresponde a `VARCHAR(26)`. As colunas que formam uma chave estrangeira usam o mesmo conjunto de caracteres e a mesma collation das colunas referenciadas. [MySQL 8.4, chaves estrangeiras](https://dev.mysql.com/doc/refman/8.4/en/create-table-foreign-keys.html)
- `SCORE` corresponde a `TINYINT UNSIGNED` com `CHECK` de 0 a 100. Um valor nulo representa uma avaliação pendente. [MySQL 8.4, restrições CHECK](https://dev.mysql.com/doc/refman/8.4/en/create-table-check-constraints.html)
- `DATE` guarda uma data de calendário. `TIMESTAMP(6)` representa um instante registrado em UTC.

`PK` indica chave primária, `FK` indica chave estrangeira e `UNIQUE` indica unicidade. Na coluna **Nulo**, **Não** significa `NOT NULL`.

## Conta e perfil

### `users`

O `USUARIO` do ER corresponde à tabela de autenticação existente. A coluna `users.ulid` é a chave primária usada nas referências das novas relações. [Esquema de autenticação](../backend/src/main/resources/db/migration/V1__authentication_schema.sql)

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
| `tipo` | `VARCHAR(20)` | Não | |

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
| `nome_arquivo` | `VARCHAR(255)` | Não | Nome de exibição do arquivo |
| `objetivo` | `VARCHAR(255)` | Não | Cargo ou foco do currículo |
| `descricao` | `TEXT` | Não | Resumo do conteúdo para avaliar o reúso |
| `criado_em` | `TIMESTAMP(6)` | Não | Data e hora da inclusão no histórico |

`UNIQUE (perfil_usuario_id, id)` permite que uma vaga referencie o currículo e seu proprietário na mesma chave.

### `vaga`

| Coluna | Domínio | Nulo | Chave ou uso |
| --- | --- | --- | --- |
| `id` | `ULID` | Não | PK |
| `usuario_id` | `ULID` | Não | FK para `users(ulid)` |
| `id_curriculo_indicado` | `ULID` | **Não** | Parte da FK composta para `curriculo` |
| `cargo` | `VARCHAR(150)` | Não | Título da vaga |
| `empresa` | `VARCHAR(150)` | Não | Empresa anunciada |
| `url_origem` | `VARCHAR(2048)` | Não | Endereço do anúncio para candidatura manual |
| `publicada_em` | `DATE` | Não | Data de publicação do anúncio |
| `encerra_em` | `DATE` | Sim | Data de encerramento informada no anúncio |
| `modalidade` | `VARCHAR(50)` | Sim | Modalidade de trabalho |
| `descricao` | `TEXT` | Não | Descrição do anúncio |
| `requisitos` | `TEXT` | Sim | Requisitos identificados na descrição |
| `score_compatibilidade` | `SCORE` | Sim | Aderência ao perfil |
| `score_chance_entrevista` | `SCORE` | Sim | Estimativa de avanço para entrevista |

- `FK (usuario_id, id_curriculo_indicado) → curriculo(perfil_usuario_id, id)`. Cada vaga aponta para um currículo da mesma conta. Um currículo pode ser indicado para várias vagas.
- `CHECK (encerra_em IS NULL OR encerra_em >= publicada_em)`.
- `CHECK (score_compatibilidade BETWEEN 0 AND 100)`.
- `CHECK (score_chance_entrevista BETWEEN 0 AND 100)`.

## Registro de uma vaga

A pesquisa fornece os dados do anúncio para avaliar a compatibilidade e estimar a chance de entrevista. A indicação compara a vaga com o objetivo e a descrição dos currículos salvos do usuário. Quando o perfil sustenta uma nova composição, o documento gerado ganha seu próprio arquivo e registro em `curriculo`. A gravação da vaga usa o ULID do currículo selecionado ou recém-gerado, e a URL do anúncio permite que o usuário prossiga com a candidatura manual.
