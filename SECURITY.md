# Política de segurança

## Escopo

Este repositório é uma **esteira de automação**. Ele guarda workflows e scripts
que operam sobre forks de terceiros e enviam PRs a repositórios upstream.

Estão no escopo:

- vazamento de credenciais em código, histórico, logs ou artefatos de Actions;
- execução de código não confiável com acesso a segredos;
- manipulação indevida do `GH_PAT` ou de qualquer token da esteira;
- alteração maliciosa de workflow, script ou baseline.

## Como reportar

**Não abra issue pública.** Use o canal privado:

1. **GitHub Security Advisories** — aba *Security* → *Report a vulnerability*
   (preferencial).
2. Se o recurso não estiver disponível, contate `@jhojhocraazy` pelo perfil do
   GitHub, sem detalhes sensíveis na primeira mensagem.

Inclua: descrição, passos de reprodução, impacto e, se possível, a correção
sugerida.

## Compromissos

| Etapa | Prazo alvo |
|---|---|
| Confirmação de recebimento | 3 dias úteis |
| Avaliação inicial e severidade | 7 dias úteis |
| Correção de falha crítica | 30 dias |
| Divulgação coordenada | após a correção |

## Segredos desta esteira

Os únicos segredos existentes são *secrets* do repositório, nunca arquivos:

| Secret | Uso | Escopo |
|---|---|---|
| `GH_PAT` | clonar/empurrar no fork e abrir PRs | `repo`, `workflow` |
| `DEEPSEEK_API_KEY` | tradução automática | API do provedor |

Regras invioláveis:

1. Nenhum segredo é escrito em arquivo, commit, issue, PR ou log.
2. Nos workflows, credenciais aparecem **somente** como interpolação de variável
   de ambiente (`$env:GH_TOKEN`); o valor é mascarado pelo GitHub nos logs.
3. Nenhum workflow usa `pull_request` ou `pull_request_target`. Código de PR de
   terceiro não recebe segredo e não é executado.
4. Rotação imediata do `GH_PAT` em caso de suspeita; o token tem escopo mínimo
   necessário.
5. PRs que tocam `.github/**`, `AGENTS.md`, `GLOSSARIO.md` ou `dashboard.json`
   exigem revisão de code owner.

## Versões suportadas

Projeto de esteira contínua: apenas a branch `main` recebe correções de
segurança. Não há releases versionadas.

## Reconhecimento

Relatos válidos são creditados no aviso de segurança, salvo pedido de anonimato.
