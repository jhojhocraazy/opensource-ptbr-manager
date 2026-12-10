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
