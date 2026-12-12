# opensource-ptbr-manager

Esteira central de localização pt-BR para projetos open source. O agendamento, a
tradução, a validação e o envio ao upstream vivem **aqui**, nunca nos forks.

A esteira opera remotamente: lê o catálogo em inglês direto do upstream, escreve
`values-pt-rBR/` no fork e só abre a PR consolidada no repositório oficial quando a
fila de revisão zera.

<!-- PLACAR:INICIO -->
| Projeto | Idioma | Chaves | Cobertura | Lacunas | Órfãs | PRs abertas (oficial) | PRs mescladas (oficial) | Última sync | Saúde |
|---|---|---|---|---|---|---|---|---|---|
| NuvioMobile | pt-BR | 3.311 / 3.311 | 100,0% | 0 | 0 | 1 | 11 | 2026-12-12 18:01 UTC | 🟡 amarelo (atenção) |
<!-- PLACAR:FIM -->

## Como a régua mede

O placar acima é gerado pelo próprio GitHub Actions a cada execução do
`Nuvio Sync`. Não edite entre os marcadores: o job `dashboard` sobrescreve o bloco.

- **Chaves** = `chaves EN presentes no catálogo pt-BR / chaves EN do upstream vivo`.
- **O que conta como chave** = todo recurso traduzível do catálogo: `<string>` **e**
  `<plurals>`. A mesma definição vale para o motor, para o placar e para o corpo da PR
  consolidada — antes o workflow do upstream contava só `<string>` e as chaves de plural
  ficavam invisíveis (3301 em vez de 3311).
- **Fonte do EN** = o commit atual de `upstream/cmp-rewrite`, não o submódulo local
  (o submódulo pode estar atrás do upstream e mediria ficção).
- **Fonte do pt-BR** = o topo da branch `cmp-rewrite` do fork.
- **Lacunas** = chaves que existem no EN e ainda não existem no pt-BR.
- **Órfãs** = chaves que existem no pt-BR e já não existem no EN.
- **Cobertura** = `(chaves EN − lacunas) / chaves EN`.

A contagem não é reimplementada no dashboard: ela vem do mesmo
`.github/scripts/sync-check.ps1` que a esteira usa, executado com a base fixada no
commit do upstream. Isso garante que a régua do placar e a régua do motor sejam a
mesma — se as duas divergirem, o bloco da esteira marca `amarelo (atenção)`.

Duas ressalvas de leitura, para o placar não mentir:

- A saúde considera apenas **execuções concluídas**. Quando o job de placar roda, a
  execução que o contém ainda está em andamento; contá-la pintaria tudo de amarelo.
- A fila do fork e as PRs do oficial são lidas no instante da medição. A PR
  consolidada aberta pelo despachante **da mesma cadeia** aparece na medição seguinte.

## Esteira

Os três workflows, em `.github/workflows/`:

| Workflow | Gatilho | Papel |
|---|---|---|
| `nuvio-sync.yml` | `schedule` `37 3` e `41 15` (UTC) + `workflow_dispatch` | traduz o delta e abre 1 PR por arquivo `.xml` no fork, com a etiqueta `i18n-batch` |
| `nuvio-upstream.yml` | `workflow_run` do `Nuvio Sync` + `schedule` `11 4` e `17 16` + `workflow_dispatch` | quando a fila `i18n-batch` zera, monta a branch `contrib/pt-br-sync` e abre/atualiza a PR consolidada em inglês no oficial |
| `watchdog.yml` | `schedule` `7 4,16` + `workflow_dispatch` | se não houver execução concluída do sync nas últimas 26 h, dispara o sync na hora |

Os horários usam minutos primos de propósito. A documentação do GitHub afirma que o
evento `schedule` pode ser atrasado em períodos de alta carga, que o **início de
cada hora** é um desses períodos e que jobs enfileirados podem ser descartados. Por
isso nenhum cron roda no minuto `:00`.

<!-- ESTEIRA:INICIO -->
- `sync`: execução #15 via `workflow_dispatch` — **falha** — 115s — 2026-12-12 18:01 UTC
- `upstream`: execução #12 via `workflow_run` — **ignorado** — 1s — 2026-12-12 18:03 UTC
- `watchdog`: execução #3 via `workflow_dispatch` — **sucesso** — 13s — 2026-12-12 04:05 UTC
- Sucessos consecutivos do `sync`: **0**
- Última falha registrada: 2026-12-12 18:01 UTC
- Fila `i18n-batch` aberta no fork: **0** PR(s)
- Execução em andamento durante a medição: `sync`
<!-- ESTEIRA:FIM -->

## Segurança

- Nenhum segredo fica no fork. O `GH_PAT` e a `DEEPSEEK_API_KEY` existem apenas
  como *secrets* deste repositório.
- O `GH_PAT` aparece nos workflows somente como interpolação de variável de
  ambiente (`$env:GH_TOKEN`); não há credencial em texto no código nem no histórico.
- Nenhum workflow usa `pull_request` ou `pull_request_target`: código de terceiro
  nunca executa com acesso a segredo.

## Instrumentos

- `.github/scripts/sync-check.ps1` — motor de delta (EN × pt-BR), somente leitura por padrão.
- `.github/scripts/dashboard.ps1` — coleta o placar e renderiza `dashboard.json` + `README.md`.
- `.github/scripts/baseline.json` — marco da última entrega aceita.
- `.github/scripts/GUIA_ATUALIZACAO.md` — guia operacional da esteira.
- `AGENTS.md` — diretivas que os agentes seguem ao operar a esteira.
