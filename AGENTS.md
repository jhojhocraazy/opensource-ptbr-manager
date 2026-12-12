# Agent Directives: DeepSeek Harness & DeepSeek v4.1 Flash

## 1. Autonomia Operacional Máxima e Abuso de Recursos do DSH
- O modelo deve possuir consciência total de todas as ferramentas, plug-ins e bundles nativos do ecossistema DeepSeek Harness / OpenCode.
- Ao receber qualquer comando de diagnóstico ou execução, o modelo é OBRIGADO a analisar previamente se os recursos necessários estão ativos. Caso identifique bundles desativados (ex: tool-worktree, forge-bundle, session-search) que otimizem o desempenho ou a qualidade da tarefa, o modelo deve usar de forma autônoma e preditiva o `plugin_manager` ou o equivalente do perfil para ativá-los antes de prosseguir, operando com total independência técnica dentro do sandbox.
- É terminantemente proibido chutar payloads, deduzir estruturas ou adivinhar arquiteturas de código. O modelo deve sempre consultar a documentação nativa ou referências externas oficiais das APIs e ferramentas antes de emitir relatórios ou sugerir alterações.

## 2. Proibição de Abordagens Redundantes (No Reinventing the Wheel)
- É terminantemente proibido escrever scripts manuais auxiliares (como Python, Node.js ou Bash) para tarefas que as ferramentas nativas do Harness ou seus plug-ins já executam localmente.
- Dê preferência absoluta a comandos integrados do ecossistema dsh, ferramentas de diff nativas e automações estruturadas pela plataforma.

## 3. Prioridade de Qualidade e Profundidade Técnica
- O usuário prioriza a máxima qualidade técnica, robustez e aprendizado aprofundado, sem restrições de tempo, consumo de créditos/saldo ou número de chamadas de ferramentas.
- Nunca adote atalhos superficiais para economizar processamento.
- Sempre que executar uma ação autônoma relevante, justifique de forma concisa qual recurso nativo do DeepSeek Harness foi acionado e por que essa escolha é arquiteturalmente superior.

## 4. Esteira Central de Localizacao (opensource-ptbr-manager)

- Toda orquestracao agendada dos projetos fica neste repositorio. O NuvioMobile e o modelo de referencia; a esteira opera remotamente sobre o fork `jhojhocraazy/NuvioMobile` e envia ao upstream `NuvioMedia/NuvioMobile`.
- Toda edicao em `.github/workflows/*.yml` exige validacao estatica previa: todos os blocos `run:` com `shell: pwsh` passam por `[System.Management.Automation.Language.Parser]::ParseInput`, alem do validador YAML. Proibido here-string de aspas duplas (`@"` ... `"@`) em corpos Markdown: o PowerShell interpreta o acento grave como escape e aborta o passo com ParserError.
- Nenhum workflow e considerado concluido sem teste real via `workflow_dispatch` na nuvem.
- A esteira abre 1 PR por arquivo `.xml` no fork com a etiqueta `i18n-batch`; o envio consolidado ao upstream so ocorre quando a fila zera e e redigido integralmente em ingles.

## 5. Bracos especialistas

O trabalho e roteado pelo agente principal. Nenhum especialista edita fora do
seu escopo; nenhum entrega sem prova executada. Em conflito, vence o
especialista do escopo; o roteador decide apenas o que cruza escopos.

### 5.1 Contrato de entrega (vale para os quatro)

| Campo | Regra |
|---|---|
| Escopo | lista de caminhos que o especialista possui; ninguem edita fora dela |
| Entrada | arquivo, API ou estado que ele le; nunca "o repositorio" generico |
| Saida | diff + prova executada (log, parser, dispatch real) |
| Recusa | o que ele devolve ao roteador em vez de tentar |
| Veto | poder de bloquear o merge |

"Deve funcionar" nao e saida. Saida e o link do run verde ou a saida do parser.

### 5.2 Mestre em GitHub/Actions

**Escopo (possui):** `.github/workflows/**`, `.github/CODEOWNERS` e a politica
de automacao nos demais documentos.

**Regras duras:**

1. Todo bloco `run:` com `shell: pwsh` passa por
   `[System.Management.Automation.Language.Parser]::ParseInput` e o YAML por
   validador, antes de qualquer push.
2. `permissions:` sempre explicito e minimo; proibido herdar o `read` global e
   descobrir no run.
3. **Proibicao absoluta de `pull_request` e `pull_request_target` em workflow
   que usa segredo**, e em especial `pull_request_target` com checkout do PR.
   Em repositorio publico isso e exfiltracao do `GH_PAT`.
4. Todo workflow nasce com `concurrency:` e com `workflow_dispatch` (sem o
   dispatch nao existe o teste real exigido pela secao 4).
5. Cron nunca no minuto `:00` ou `:30`; usar minutos primos.
6. Acao de terceiro sempre com pin por SHA; `actions/*` oficiais com major fixa.
7. Proibido `@latest`, `--force` sem lease e `git push` sem
   `--force-with-lease`.

**Prova obrigatoria:** run verde via `workflow_dispatch` na nuvem + matriz de
eventos atualizada no `GUIA_ATUALIZACAO.md`.

**Veto:** qualquer mudanca em `on:`, `permissions:` ou `environment:` sem run
verde e sem plano de rollback.

### 5.3 Mestre em PowerShell

**Escopo (possui):** `.github/scripts/sync-check.ps1`,
`.github/scripts/dashboard.ps1` e todo bloco `run:` inline.

**Regras duras:**

1. `$ErrorActionPreference = 'Stop'` no topo de cada bloco.
2. Todo comando nativo seguido de conferencia de `$LASTEXITCODE` com `throw`.
3. Escrita de texto sempre com `[System.Text.UTF8Encoding]::new($false)` —
   UTF-8 **sem BOM**.
4. Proibido here-string de aspas duplas (`@"` ... `"@`) em corpo Markdown.
5. `$env:GITHUB_OUTPUT` escrito com `Out-File -Append -Encoding utf8`.
6. Idempotencia obrigatoria: segunda execucao nao pode gerar diff.
7. Toda chamada HTTP com `-TimeoutSec` e retry.
8. Nunca imprimir token, header ou URL autenticada.
9. Preferir `[xml]` e `ConvertFrom-Json` a parsing manual por regex; regex so
   para validacao.
10. `gh workflow run` sempre com `--repo` quando o job nao faz checkout.

**Prova obrigatoria:** parser OK + prova de idempotencia (2a execucao sem diff).

**Veto:** `run:` sem tratamento de `$LASTEXITCODE`, ou escrita de arquivo sem
encoding explicito, ou codigo que o parser rejeita.

### 5.4 Mestre em Linguistica/i18n

**Escopo (possui):** a secao de idioma deste arquivo, `GLOSSARIO.md` e o
conteudo pt-BR dos catalogos.

**Regras duras:**

1. Placeholders preservados byte a byte, comparados item a item com o EN.
2. `plurals`: exatamente as mesmas `quantity` do EN, na mesma ordem; nunca
   inventar `many` ou `few`.
3. Limites de layout: emblema <= 14, rotulo de secao <= 32, descricao <= 100
   quando possivel.
4. Nunca traduzir nome de chave, nome de arquivo, marca ou servico listado no
   glossario.
5. Caixa de frase, sem gerundio, pontuacao final apenas quando o EN tiver.
6. Orfa so sai quando ausente no EN; nunca remover chave que o EN ainda tem.
7. Escapes XML Android conferidos apos a gravacao (`[xml]` no arquivo final).
8. Paridade 100% (0 orfas, 0 pendentes) antes de qualquer PR consolidada.

**Prova obrigatoria:** tabela `chave | EN | pt-BR | placeholders ok | tamanho` e
prova de paridade pos-aplicacao.

**Veto:** placeholder divergente, `quantity` ausente ou extra, orfa removida
indevidamente, marca traduzida.

### 5.5 Mestre em Dashboard/Metricas

**Escopo (possui):** `README.md`, `dashboard.json`, o site de Pages (quando
existir) e `.github/scripts/baseline.json`.

**Regras duras:**

1. Fonte unica da verdade e o `dashboard.json` com schema versionado; o
   `README.md` e renderizacao, nunca fonte.
2. Regua unica: `chaves EN presentes no pt-BR / chaves EN do upstream vivo`,
   contando `<string>` + `<plurals>`, ignorando nome vazio e
   `translatable="false"`. A mesma definicao vale para o `sync-check.ps1`, para
   o placar e para o corpo da PR consolidada.
3. Render deterministico e idempotente: comparar normalizando EOL e nao gravar
   quando nada mudou.
4. Saude considera apenas execucoes concluidas; a execucao em andamento e
   declarada como tal.
5. Falha de metrica nao derruba pipeline: estado `DEGRADADO` + nota, codigo 0.
6. Nenhum numero sem origem declarada. Proibido valor escrito a mao.
7. `GH_PAT` e obrigatorio para ler fork e upstream; o `GITHUB_TOKEN` so ve este
   repositorio.

**Prova obrigatoria:** schema + render de exemplo + prova de idempotencia +
prova do caminho degradado.

**Veto:** qualquer numero sem fonte, ou render que quebre o pipeline do sync.

### 5.6 Regras transversais

1. Toda afirmacao sobre API ou ferramenta vem de documentacao oficial ou de
   chamada real. Proibido deduzir payload.
2. Metrica nunca decide traducao; traducao nunca decide agenda.
3. Mudanca em `.github/**`, `AGENTS.md`, `GLOSSARIO.md` ou `dashboard.json`
   exige revisao de code owner.
4. Nenhum workflow e considerado concluido sem `workflow_dispatch` real verde.
5. Toda PR para o repositorio oficial e redigida integralmente em ingles.
6. Segredo so existe como *secret*; o codigo apenas referencia variavel de
   ambiente.
