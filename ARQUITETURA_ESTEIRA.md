# Arquitetura da esteira de localização

Documento didático de apoio. Explica como a fábrica de tradução do NuvioMobile funciona, quem faz o quê, em que horário e o que impede a esteira de parar em silêncio. Todos os horários estão em UTC e em GMT-3 (Brasília/Tocantins).

---

## Visão geral em uma frase

O **manager** vigia o **repositório oficial**, prepara as traduções no **fork** para revisão humana e devolve o catálogo aprovado ao **oficial** por uma única PR consolidada em inglês, com uma rede de guardiões garantindo que nenhuma etapa fique parada por falha de agendamento.

---

## Os 3 Prédios

### 1. Prédio do Comando — `jhojhocraazy/opensource-ptbr-manager`

Repositório privado, não-fork. É onde mora toda a inteligência da esteira:

- `.github/workflows/nuvio-sync.yml` — o **Coletor** (detecta delta, traduz, limpa órfãs, abre PR por arquivo);
- `.github/workflows/nuvio-upstream.yml` — o **Despachante** (confere a fila, monta a branch consolidada e abre a PR no oficial);
- `.github/workflows/watchdog.yml` — o **Vigia** (duas redes de segurança independentes);
- `.github/workflows/powershell-lint.yml` e o CodeQL — guarda de qualidade dos próprios workflows;
- `.github/scripts/sync-check.ps1` — motor de comparação EN × pt-BR;
- `.github/scripts/baseline.json` — marco da última entrega aceita;
- `dashboard.json` e `docs/index.html` — placar publicado no GitHub Pages;
- `AGENTS.md`, `GLOSSARIO.md` — regras de tradução enviadas no prompt da API.

Guarda os únicos segredos da esteira: `GH_PAT` e `DEEPSEEK_API_KEY`.

### 2. Prédio da Oficina — `jhojhocraazy/NuvioMobile` (fork)

Local de trabalho e revisão humana. Aqui nascem as PRs pequenas, **uma por arquivo XML**, cada uma com a etiqueta `i18n-batch`. O revisor lê, comenta e mescla. O fork não tem workflows de sincronização nem segredos de automação: nada roda nele além dos builds e triagens do próprio aplicativo.

### 3. Prédio da Entrega — `NuvioMedia/NuvioMobile` (oficial)

Repositório do desenvolvedor. Recebe somente traduções, por uma PR consolidada redigida integralmente em inglês. Nenhum script, workflow ou baseline cruza essa fronteira.

---

## As 5 Etapas

### Etapa 1 — Coleta (Nuvio Sync, parte de detecção)

O Coletor clona o fork, busca o upstream vivo (`NuvioMedia:cmp-rewrite`), lê o `values/` **do ref do upstream** (nunca o do fork, que pode estar defasado) e roda o `sync-check.ps1`. O resultado é o delta: chaves novas, modificadas e órfãs por arquivo, medido contra o `baseline.json`.

### Etapa 2 — Tradução automática

Para cada arquivo com delta, o Coletor:

1. cria a branch `i18n/xml-<slug>` **a partir de `origin/cmp-rewrite`** — garantindo que a PR carregue um único arquivo;
2. monta o prompt com `AGENTS.md`, `GLOSSARIO.md` e a lista `{chave, tipo, en, pt_atual}`;
3. chama `https://api.deepseek.com/chat/completions` com `model=deepseek-chat` e `response_format=json_object`;
4. valida a resposta: todas as chaves presentes, placeholders idênticos ao EN, emblemas reais ≤ 14, quantities de `plurals` iguais às do EN;
5. aplica no XML: remove órfãs, atualiza modificadas e insere novas ancoradas na vizinha do EN;
6. confere paridade final (0 órfãs, 0 pendentes) e reparseia o XML.

### Etapa 3 — Lote por arquivo

Cada arquivo gera **uma PR própria** no fork, com a etiqueta `i18n-batch`, corpo com as 11 seções do template, a tabela "Chave | en-US | pt-BR" em `<details>` e a lista de órfãs removidas. O mesmo push é reaproveitado se a branch já existir (lease calculado por `ls-remote`).

### Etapa 4 — Revisão humana e mesclagem

O revisor confere a tabela, ajusta o que quiser e mescla. Enquanto **qualquer** PR `i18n-batch` estiver aberta, o Despachante segura o envio. A fila é o freio: nada vai ao oficial antes da revisão.

### Etapa 5 — Despacho consolidado (Nuvio Upstream)

Com a fila zerada, o Despachante:

1. confirma que há delta aprovado comparando o `values-pt-rBR` do fork contra o oficial;
2. clona o fork, cria `contrib/pt-br-sync` a partir de `upstream/cmp-rewrite`;
3. apaga o `values-pt-rBR` do oficial e copia o do fork — **só esse diretório**;
4. valida os 10 arquivos XML;
5. monta o corpo em inglês com resumo dinâmico (arquivos, linhas + / -, paridade) e a tabela "Key | en-US | pt-BR" em `<details>`;
6. abre ou atualiza a PR no oficial, com retry de 3 tentativas e 5 s entre elas.

---

## Os 3 Guardiões Invisíveis

### Guardião 1 — Vigia do Coletor (`watchdog.yml`, job `vigiar`)

Se não houver execução concluída do Nuvio Sync nas últimas **26 horas**, dispara `nuvio-sync.yml` na hora. Cobre schedule atrasado ou descartado pelo GitHub.

### Guardião 2 — Vigia do Despachante (`watchdog.yml`, job `despachante`)

Dispara `nuvio-upstream.yml` somente quando **todas** as condições valem ao mesmo tempo:

- fila `i18n-batch` zerada (0 PRs abertas no fork);
- diferença aprovada em `values-pt-rBR/` entre fork e oficial;
- nenhuma PR consolidada aberta no oficial (`head=jhojhocraazy:contrib/pt-br-sync`);
- nenhuma execução concluída do Nuvio Upstream nas últimas **3 horas**.

Em qualquer outro caso, registra "despachante saudável / nada pendente" e encerra.

### Guardião 3 — Encadeamento e travas invisíveis

- `workflow_run`: ao terminar com sucesso, o Nuvio Sync dispara o Despachante sozinho;
- `concurrency`: grupos distintos impedem duas execuções simultâneas da mesma esteira;
- retry de 3× no `gh pr create`/`edit`: tolera a propagação de referência do GitHub;
- validação estática: `powershell-lint.yml` e CodeQL barram workflow quebrado antes de chegar à nuvem;
- guardas internas: sem `GH_TOKEN`, sem chave DeepSeek ou com delta zero, a esteira para de forma explícita em vez de abrir PR incompleta.

---

## Horários exatos

| Papel | Workflow | Cron (UTC) | UTC | GMT-3 (Brasília/Tocantins) |
| --- | --- | --- | --- | --- |
| Coletor | Nuvio Sync | `37 3 * * *` | 03:37 | **00:37** |
| Coletor | Nuvio Sync | `41 15 * * *` | 15:41 | **12:41** |
| Despachante | Nuvio Upstream | `13 * * * *` | minuto 13 de cada hora | **minuto 13 de cada hora** (ex.: 10:13, 11:13) |
| Vigia | Watchdog Sync | `7 4,16 * * *` | 04:07 e 16:07 | **01:07 e 13:07** |

Observações:

- O GitHub atrasa e, eventualmente, descarta `schedule` em horários de pico; por isso os crons usam minutos "primos" fora do topo da hora e existe o Vigia.
- `Nuvio Upstream` também aceita `workflow_dispatch` manual e é disparado pelo `workflow_run` após o Coletor.
- O Nuvio Sync também aceita `workflow_dispatch`.

---

## Regras de ouro

1. **1 PR = 1 arquivo XML** no fork, sempre com `i18n-batch`.
2. **Fila zerada** é pré-requisito para o envio oficial.
3. **PR oficial é em inglês**, com as 11 seções e os 21 checkboxes do template intactos.
4. **Nunca** abrir a PR oficial manualmente; o Despachante é o único autor.
5. Toda edição em workflow passa por YAML + `[System.Management.Automation.Language.Parser]::ParseInput` (0 erros), UTF-8 sem BOM e **zero here-string `@"`** em Markdown.
6. O fork não guarda segredo de automação.

---

## Como observar o que está acontecendo

```powershell
# últimas execuções do manager
gh run list --repo jhojhocraazy/opensource-ptbr-manager --limit 15

# fila de revisão no fork
gh pr list --repo jhojhocraazy/NuvioMobile --label i18n-batch --state open

# PR consolidada no oficial
gh api "repos/NuvioMedia/NuvioMobile/pulls?state=open&head=jhojhocraazy:contrib/pt-br-sync"

# paridade EN x pt-BR (Marco Zero)
gh api "repos/NuvioMedia/NuvioMobile/compare/cmp-rewrite...jhojhocraazy:cmp-rewrite" --jq '.files[].filename'
```
