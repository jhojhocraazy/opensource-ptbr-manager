# Como contribuir

Obrigado pelo interesse. Este repositório é a **esteira central** de localização
pt-BR: ele agenda, traduz, valida e envia PRs aos repositórios upstream.

## Antes de abrir um PR

1. Abra uma issue descrevendo o problema ou a proposta. Mudanças de arquitetura,
   de dependências ou de gatilho de agendamento exigem aprovação prévia.
2. Leia o [AGENTS.md](AGENTS.md) — ele define os quatro braços especialistas e
   as provas obrigatórias de cada um.
3. Para terminologia, a fonte da verdade é o [GLOSSARIO.md](GLOSSARIO.md).

## O que é aceito

- Correção de defeito reproduzível em workflow ou script.
- Melhoria de robustez com justificativa técnica.
- Documentação que corrija uma informação errada.
- Novos projetos na esteira, com configuração de fontes no `sync-check.ps1`.

## O que não é aceito

- Refatoração cosmética misturada com correção funcional.
- Troca de ação de terceiro sem *pin* e sem justificativa.
- `pull_request` ou `pull_request_target` em workflow que usa segredo.
- Tradução aplicada à mão no fork sem passar pela esteira.
- Commit que altere `baseline.json` sem execução verde anterior.

## Regras técnicas obrigatórias

1. **Validação antes do push**: YAML válido e **todos** os blocos `run:` com
   `shell: pwsh` aprovados por
   `[System.Management.Automation.Language.Parser]::ParseInput`.
2. **UTF-8 sem BOM** em todo arquivo gerado por script.
3. Proibido *here-string* de aspas duplas (`@"` … `"@`) em corpo Markdown: o
   PowerShell interpreta o acento grave como escape e aborta o passo.
4. Nenhum workflow é considerado pronto sem execução real via
   `workflow_dispatch` na nuvem.
5. Idempotência: rodar duas vezes não pode produzir diff na segunda.
6. `$LASTEXITCODE` é conferido após todo comando nativo.

## Mensagens de commit

Formato: `tipo(escopo): assunto no imperativo`.

| Tipo | Uso |
|---|---|
| `feat` | recurso novo na esteira |
| `fix` | correção de defeito |
| `chore` | manutenção sem mudança de comportamento |
| `ci` | workflow e automação |
| `docs` | documentação |

## Fluxo de PR

1. Descreva o problema, a solução e a prova executada (link do run ou saída).
2. Preencha o checklist do template.
3. Toda PR que toca `.github/**` exige revisão de `@jhojhocraazy`.

## Localização

Só a esteira escreve nos catálogos `values-pt-rBR/`. Contribuições de tradução
entram como mudança no `GLOSSARIO.md` ou como revisão da PR aberta no fork.
