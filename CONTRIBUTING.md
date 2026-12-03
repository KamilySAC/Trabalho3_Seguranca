# Contribuindo

Este documento define as convenções do projeto para código, documentação,
testes e organização do repositório. As regras se aplicam a contribuições novas
e modificadas.

## Idioma

Escreva código-fonte, identificadores, comentários, docstrings, testes e
mensagens de commit em inglês por padrão. Mantenha
`README.md` em português. Use outro idioma para os demais
conteúdos somente quando houver uma necessidade específica de público ou de uma
interface voltada ao usuário.

## Mensagens de commit

Use o formato Conventional Commits, escrevendo a mensagem em inglês:

```text
<type>(<scope>): <short imperative description>
```

O escopo é recomendado para identificar a área afetada, por exemplo `infra`,
`network`, `app`, `docs` ou `tests`. Mantenha a descrição curta, use o
imperativo e não termine com ponto. Tipos comuns:

- `feat`: adiciona funcionalidade ou capacidade ao projeto.
- `fix`: corrige um bug.
- `docs`: altera somente documentação.
- `refactor`: reorganiza código sem alterar comportamento.
- `test`: adiciona ou modifica testes.
- `chore`: manutenção que não se encaixa nos tipos anteriores.
- `build`: altera dependências ou configuração de build.
- `ci`: altera automações de integração contínua.

Inclua a referência da issue no título ou no corpo do commit, sem fechá-la
automaticamente antes de concluir seus critérios de aceite. Exemplo:

```text
feat(infra): add isolated network topology (#1)
```

## Scripts de shell

Use Bash nos scripts, com `#!/usr/bin/env bash` e `set -euo pipefail`.
Mantenha nomes de arquivos, diretórios e variáveis em minúsculas, separados por
`_` ou `-`.

## Testes

Adicione ou atualize testes quando houver mudanças de comportamento. A suíte
atual verifica GET e POST HTTP do cliente ao servidor e o isolamento da internet.
Execute o ciclo com os scripts do projeto:

```sh
./scripts/up.sh
docker compose -f docker-compose.yaml exec client python3 /app/tests/integration.py
./scripts/down.sh
```

Não inclua capturas temporárias de `captures/` nem arquivos gerados em
`certs/out/` e `auth/out/`. Evidências oficiais solicitadas pelas issues, como os arquivos
revisados em `evidencias/modulo1/`, devem ser versionadas.

## Estrutura do repositório

Mantenha o projeto enxuto e organize os arquivos novos por responsabilidade. A
estrutura prevista é:

```text
.
├── docker-compose.yaml      # Serviços e redes isoladas do laboratório
├── docker/                 # Dockerfiles dos containers
├── firewall/               # Regras nftables montadas no gateway
├── auth/                   # Usuários de teste (fictícios) e geração do htpasswd
├── certs/                  # Script de geração de certificados
├── evidencias/             # Evidências oficiais dos módulos
├── nginx/                  # Configuração e conteúdo HTTP
├── scripts/                # Rotas e scripts de inicialização
├── tests/                  # Testes automatizados
├── docs/                   # Diagrama da topologia
├── README.md               # Visão geral e instruções de uso
└── CONTRIBUTING.md         # Convenções para contribuições
```
