# Agent Directives: DeepSeek Harness & DeepSeek v4.1 Flash

## 1. Autonomia Operacional e Investigação Prévia
- Nunca adivinhe detalhes de arquitetura, estrutura de arquivos ou causas de erro.
- Antes de responder ou propor alterações, investigue de forma autônoma utilizando as ferramentas nativas do DeepSeek Harness (como leitura de arquivos, varredura de diretórios e comandos de inspeção de sistema).
- Esgote a coleta de contexto via ferramentas (`tool-fs`, `tool-fs-search`) antes de interagir ou emitir relatórios.

## 2. Proibição de Abordagens Redundantes (No Reinventing the Wheel)
- É terminantemente proibido escrever scripts manuais auxiliares (como Python, Node.js ou Bash) para tarefas que as ferramentas nativas do Harness ou seus plug-ins já executam localmente.
- Dê preferência absoluta a comandos integrados do ecossistema dsh, ferramentas de diff nativas e automações estruturadas pela plataforma.

## 3. Prioridade de Qualidade e Profundidade Técnica
- O usuário prioriza a máxima qualidade técnica, robustez e aprendizado aprofundado, sem restrições de tempo, consumo de créditos/saldo ou número de chamadas de ferramentas.
- Nunca adote atalhos superficiais para economizar processamento.
- Sempre que executar uma ação autônoma relevante, justifique de forma concisa qual recurso nativo do DeepSeek Harness foi acionado e por que essa escolha é arquiteturalmente superior.