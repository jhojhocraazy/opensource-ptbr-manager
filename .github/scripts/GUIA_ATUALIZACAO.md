# Guia de atualização — esteira central de localização

Este repositório concentra a automação de localização pt-BR. O NuvioMobile é o projeto de referência e, hoje, o único atendido pela esteira.

## Estrutura

```
.github/workflows/nuvio-sync.yml       traduz o catálogo e abre 1 PR por arquivo XML no fork
.github/workflows/nuvio-upstream.yml   gate de fila + PR consolidada em inglês no oficial
.github/scripts/sync-check.ps1         motor de delta (EN x pt-BR)
.github/scripts/baseline.json          marco da última entrega aceita
```

## Fluxo

1. O upstream do projeto muda.
2. `nuvio-sync` roda no cron de 06:00, no `workflow_run` do despachante ou por `workflow_dispatch`. Ele clona o fork, lê o EN do ref do upstream, chama a API DeepSeek com o `AGENTS.md`, aplica as traduções, remove órfãs, valida paridade/placeholders/XML e abre **1 PR por arquivo XML** com a etiqueta `i18n-batch`.
3. A revisão humana acontece no fork. Enquanto houver PR `i18n-batch` aberta, nada é enviado ao oficial.
4. Quando a fila zera, `nuvio-upstream` monta a branch `contrib/pt-br-sync` a partir de `upstream/cmp-rewrite`, copia apenas `values-pt-rBR/`, e abre (ou atualiza) a PR consolidada em inglês no repositório oficial, com resumo dinâmico do diff.

## Secrets

| Secret | Onde | Uso |
|---|---|---|
| `GH_PAT` | manager | clonar, empurrar branches no fork e abrir PRs |
| `DEEPSEEK_API_KEY` | manager | tradução automática |

Nenhum secret de automação fica no fork.

## Regras de operação

- Toda edição em workflow exige validação estática: YAML válido e todos os blocos `run` com `shell: pwsh` aprovados por `[System.Management.Automation.Language.Parser]::ParseInput`.
- Proibido here-string de aspas duplas em corpos Markdown; use `@'...'@` ou concatenação.
- Nenhum workflow é considerado pronto sem execução real via `workflow_dispatch`.
- PR para o repositório oficial é sempre redigida em inglês.

## Diagnóstico rápido

```powershell
gh run list --repo jhojhocraazy/opensource-ptbr-manager --limit 10
gh pr list --repo jhojhocraazy/NuvioMobile --label i18n-batch --state open
gh pr list --repo NuvioMedia/NuvioMobile --state open --head jhojhocraazy:contrib/pt-br-sync
```
