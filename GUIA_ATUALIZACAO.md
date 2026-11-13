# GUIA_ATUALIZACAO — Delta Sync pt-BR

**Versão:** 1.0.0  
**Última atualização:** 2026-11-12  
**Ferramenta:** [`sync-check.ps1`](./sync-check.ps1)  
**Escopo:** better-lyrics, BitChord, DNSToggle, NuvioMobile, TizenTube, torbox-app, ytdlnis

Este guia descreve a manutenção contínua das traduções pt-BR quando os repositórios
upstream recebem chaves novas ou alteradas. A regra central é uma só:

> **Traduzir somente o delta. Nenhuma tradução já validada é reescrita, reformatada
> ou “melhorada” de passagem.**

O sistema foi desenhado para ser conservador: ele diagnostica, mas não altera os
repositórios. Quem decide traduzir, revisar e commitar é a sessão isolada de cada
projeto, com os prompts da seção 8.

---

## 1. O que o sistema faz — e o que ele não faz

### Faz

- Lê o estado Git de cada repositório: branch, commit, commits à frente/atrás e
  alterações locais não commitadas.
- Consulta o remoto com `git -c http.sslBackend=openssl fetch origin`.
- Compara as **chaves dos arquivos-fonte em inglês** entre a base da tradução e o
  upstream, detectando chaves adicionadas, modificadas e removidas.
- Mede a cobertura do pt-BR em relação às chaves da base (presença de chave, não
  qualidade da tradução).
- Exibe uma tabela de diagnóstico ou um documento JSON.
- Opcionalmente grava `.sync-baseline.json` para fixar a base de comparação.

### Não faz

- Não executa `git pull`, `merge`, `rebase`, `checkout`, `reset`, `stash` ou `clean`.
- Não altera arquivos de tradução.
- Não commita, não faz push e não cria branches.
- Não traduz automaticamente.
- Não substitui os gates de validação de cada projeto (`npm`, `bun`, `gradlew`,
  `node --check`).

A única escrita em `.git` é o `fetch` (metadados de remote-tracking). A única escrita
em disco é o `.sync-baseline.json`, e somente quando `-UpdateBaseline` é passado
explicitamente. Em `-ReadOnly`, não há nem fetch nem escrita.

---

## 2. Mapa dos arquivos de tradução

| Repositório | Branch acompanhada | Fonte EN | Alvo pt-BR | Formato / particularidade |
|---|---|---|---|---|
| better-lyrics | `master` | `_locales/en/messages.json` | `_locales/pt_BR/messages.json` | Chrome JSON (`chave → message`); 643 chaves |
| BitChord | `main` | `app/src/main/res/values/strings.xml`<br>`sharedUi/src/commonMain/composeResources/values/strings.xml`<br>`wearos/src/main/res/values/strings.xml` | `values-pt/strings.xml` nos três módulos | XML Android; **`values-pt`, não `values-pt-rBR`**; 90 chaves duplicadas app↔sharedUi |
| DNSToggle | `main` | `app/src/main/res/values/strings.xml` | `app/src/main/res/values-pt-rBR/strings.xml` | XML; 174 strings traduzíveis + `app_name` (`translatable="false"`) + 1 `<plurals>` |
| NuvioMobile | `cmp-rewrite` | `composeApp/src/commonMain/composeResources/values/*.xml` (8 arquivos) | `composeApp/src/commonMain/composeResources/values-pt-rBR/*.xml` | XML; famílias de status, badges curtos |
| TizenTube | `main` | `mods/translations/resources/en.json` | `mods/translations/resources/pt-BR.json` | JSON aninhado (8 seções); limites de densidade por slot |
| torbox-app | `main` | `src/i18n/messages/en.json` | `src/i18n/messages/pt-BR.json` (delta) + `inherited.json` (ledger) | JSON aninhado; modelo delta+inherited; exclui `Admin.*` e `CustomViews.presets.*` |
| ytdlnis | `main` | `app/src/main/res/values/strings.xml`<br>`app/src/main/res/values/arrays.xml` | `app/src/main/res/values-pt-rBR/strings.xml`<br>`app/src/main/res/values-pt-rBR/arrays.xml` | XML + arrays; só `countries` e `language_names` são traduzíveis em arrays |

**Fora do escopo do script:** metadados Fastlane (`fastlane/metadata/android/pt-BR/`),
READMEs, documentação e textos de `values-pt` (variante europeia). Eles continuam
sendo responsabilidade da revisão manual de cada projeto.

---

## 3. Pré-requisitos

- Windows com **PowerShell 7+** (`pwsh`). O Windows PowerShell 5.1 não é suportado
  (`ConvertFrom-Json -AsHashtable` e o desenho de execução exigem 7+).
- **Git 2.30+** no `PATH`.
- Acesso HTTPS aos remotos GitHub. O `fetch` usa
  `-c http.sslBackend=openssl`; o script também desliga prompts interativos
  (`GIT_TERMINAL_PROMPT=0`, `GCM_INTERACTIVE=never`).
- Execução a partir da raiz do workspace, onde estão as 7 pastas e o script.

Conferência rápida:

```powershell
pwsh --version
git --version
Test-Path .\sync-check.ps1
Get-ChildItem -Directory | Select-Object -ExpandProperty Name
```

---

## 4. Como rodar o `sync-check.ps1`

### Comando principal

```powershell
pwsh -NoProfile -File .\sync-check.ps1
```

Esse é o modo normal: faz `fetch` dos 7 remotos, compara as fontes EN e mostra a
tabela. Ele **não** altera o working tree.

### Parâmetros

| Parâmetro | Efeito | Quando usar |
|---|---|---|
| `-ReadOnly` | Não faz `fetch` e não grava baseline. Usa apenas as referências `origin/*` já existentes. | Diagnóstico conservador, CI sem rede, auditoria |
| `-NoFetch` | Não consulta a rede, mas permite `-UpdateBaseline`. | Diagnóstico offline com refs já baixadas |
| `-Repo <nomes>` | Analisa só os repositórios indicados; aceita vírgula ou array. | Sessão isolada de um projeto |
| `-Json` | Emite um único documento JSON no stdout, sem tabela. | Alimentar prompts, automação, CI |
| `-UpdateBaseline` | Grava `.sync-baseline.json` com o commit upstream atual dos repositórios sem pendências e com cobertura 100%. | Fechar um ciclo de sincronização |
| `-Force` | Permite atualizar o baseline mesmo com pendências ou lacunas. | **Evitar**; só com decisão consciente |
| `-FailOnPending` | Retorna código 1 se houver chave nova/alterada. | Gate de CI |
| `-DetailLimit <n>` | Máximo de nomes de chave por categoria no relatório (0–50). Padrão 8. | Relatórios mais curtos ou completos |
| `-Root <caminho>` | Raiz do workspace. Padrão: pasta do script. | Execução de outro diretório |

### Exemplos

```powershell
# Diagnóstico completo, com fetch
pwsh -NoProfile -File .\sync-check.ps1

# Sem rede e sem escrita
pwsh -NoProfile -File .\sync-check.ps1 -ReadOnly

# Delta de um projeto em JSON (ideal para a sessão isolada)
pwsh -NoProfile -File .\sync-check.ps1 -Repo NuvioMobile -Json

# Dois projetos, sem rede
pwsh -NoProfile -File .\sync-check.ps1 -ReadOnly -Repo NuvioMobile,ytdlnis -Json

# Gate de CI: falha se houver qualquer pendência
pwsh -NoProfile -File .\sync-check.ps1 -ReadOnly -FailOnPending

# Fixar a base após concluir um ciclo (só repositórios sem pendências e com cobertura 100%)
pwsh -NoProfile -File .\sync-check.ps1 -UpdateBaseline
```

> Via `pwsh -File`, `-Repo A,B` chega como uma string; o script normaliza a lista
> separando por vírgulas. Dentro de uma sessão PowerShell, `-Repo A,B` ou
> `-Repo @('A','B')` também funcionam.

### Códigos de saída

| Código | Significado |
|---|---|
| `0` | Diagnóstico concluído, sem erro de execução |
| `1` | Há pendências e `-FailOnPending` foi usado |
| `2` | Erro de parâmetro, repositório inexistente, Git ausente ou falha inesperada |

Pendências **não** são erro por padrão. Isso é intencional: o comando é de
diagnóstico, não de gate.

---

## 5. Como ler a tabela

```text
PROJETO       BRANCH      HEAD     REMOTO    ESTADO           NOVAS  MODIF.   REMOV. COBERTURA     LOCAL
```

| Coluna | Significado |
|---|---|
| `PROJETO` | Nome do repositório |
| `BRANCH` | Branch local atual |
| `HEAD` | Commit local abreviado |
| `REMOTO` | `=` igual ao upstream; `↑N` commits locais à frente; `↓N` commits upstream ausentes |
| `ESTADO` | Resultado do delta de tradução |
| `NOVAS` | Chaves adicionadas no upstream desde a base |
| `MODIF.` | Chaves existentes cujo texto EN mudou |
| `REMOV.` | Chaves removidas no upstream (traduções órfãs) |
| `COBERTURA` | % das chaves da base presentes no pt-BR; `(N)` = quantas faltam |
| `LOCAL` | `limpo` ou `N alt.` de alterações não commitadas |

### Estados

| Estado | Significado | Ação |
|---|---|---|
| `Atualizado` | Nenhuma chave nova/alterada no upstream desde a base | Se `REMOTO` mostra `↓N`, há código novo, mas nenhuma string nova; pode fixar baseline ou puxar código |
| `Novas strings` | Há `added + modified` para traduzir | Abrir a sessão isolada com o prompt da seção 8 |
| `Removidas` | O upstream removeu chaves; há traduções órfãs | Revisar manualmente; não apagar sem confirmação |
| `Lacunas pt-BR` | O upstream não mudou, mas faltam chaves no pt-BR | Investigar cobertura antes de avançar o baseline |
| `Sem remoto` | Branch sem upstream rastreável | Configurar `git branch --set-upstream-to` ou verificar o remoto |
| `Erro` | Falha de Git, disco, parse ou permissão | Ler a seção `ERROS` e o troubleshooting |

### Distinção importante

`Atualizado` significa **nenhuma string nova para traduzir**. Não significa que o
código local está na mesma versão do upstream. Um repositório pode estar `↓6` commits
atrás e ainda assim estar `Atualizado` em tradução — foi o caso do better-lyrics no
diagnóstico inicial, cujos 6 commits eram apenas bumps de dependência.

O contrário também existe: `↓27` commits sem nenhuma string nova (NuvioMobile teve
strings, mas o número de commits não é o critério). **O critério é sempre o delta de
chaves, não a contagem de commits.**

---

## 6. Base da comparação e `.sync-baseline.json`

### Base padrão: HEAD local

Sem baseline registrado, o script compara:

```text
fontes EN do HEAD local  ×  fontes EN do upstream (origin/<branch>)
```

O HEAD local é a versão sobre a qual a tradução foi construída. Commits locais que só
mexem em `values-pt`, `pt-BR.json` etc. não alteram essa base, porque as fontes EN
permanecem iguais.

### Baseline explícito

`.sync-baseline.json` (na raiz, opcional) fixa um commit por repositório:

```json
{
  "schemaVersion": 1,
  "updatedAt": "2026-11-12T...",
  "repos": {
    "ytdlnis": {
      "baseCommit": "d20f6a83e...",
      "upstreamRef": "origin/main",
      "updatedAt": "2026-11-12T...",
      "note": "Base fixada após ciclo de sincronização"
    }
  }
}
```

Quando existe, o script usa `baseCommit` em vez do HEAD. Isso protege o diagnóstico
em dois cenários:

1. o HEAD local avançou com commits que não são a base da tradução;
2. alguém mergeou upstream no local sem traduzir — o delta continua aparecendo contra
   a base antiga, em vez de sumir.

O arquivo é **opcional**. Sem ele, o relatório mostra `base=... (HEAD)`.

### Quando rodar `-UpdateBaseline`

Somente quando o repositório estiver **sem pendências e sem lacunas** (`NOVAS = 0`,
`MODIF. = 0`, cobertura 100%). O script recusa atualizar repositórios com pendências ou
lacunas, a menos que `-Force` seja usado.

```powershell
pwsh -NoProfile -File .\sync-check.ps1 -UpdateBaseline
```

A ordem correta de um ciclo é:

```text
check → traduzir delta → validar → commitar → check novamente (pending = 0, cobertura 100%) → UpdateBaseline
```

### Por que `-Force` é perigoso

`-Force` avança a base para o upstream **mesmo com chaves não traduzidas ou lacunas**. No próximo
check, essas chaves deixam de aparecer como novidade upstream e passam a aparecer, no
máximo, como lacuna de cobertura. Você perde o sinal de “isto chegou agora e precisa de
tradução”. Use apenas para recuperar um baseline corrompido ou após uma decisão
explícita de descartar o delta.

### Baseline inválido

Se o commit do baseline não existir mais localmente (force-push, clone novo, `gc`),
o script avisa e cai para o HEAD. Nesse caso:

```powershell
# Reconstruir a base a partir do estado atual, depois de conferir o delta
pwsh -NoProfile -File .\sync-check.ps1 -UpdateBaseline
```

---

## 7. Ciclo Delta — passo a passo

### 7.1 Antes de qualquer coisa

```powershell
pwsh -NoProfile -File .\sync-check.ps1
```

Leia a tabela e a seção `PROTEÇÃO DO TRABALHO LOCAL`. Se o repositório do ciclo tiver
alterações não commitadas, **commite-as ou stash-e-as antes de puxar código**. O script
não toca nelas, mas um `git pull` posterior pode conflictuar com o mesmo arquivo de
locale.

### 7.2 Se o repositório estiver `Atualizado`

1. Se `REMOTO` for `=`, nada a fazer.
2. Se `REMOTO` mostrar `↓N`, há código novo sem string nova. Você pode:
   - puxar o código agora (seção 10); ou
   - apenas fixar o baseline (`-UpdateBaseline`) e deixar o código para depois.

### 7.3 Se houver `Novas strings`

1. Abra a **sessão isolada** do repositório (uma por projeto).
2. Copie o prompt correspondente da seção 8.
3. A sessão vai rodar o check em JSON, confirmar o delta no `git diff`, traduzir
   somente as chaves listadas, validar e entregar o diff.
4. Revise o diff. Rode os gates do projeto você mesmo, se possível.
5. Autorize o commit (o prompt não commita sozinho sem autorização).
6. Rode o check de novo: `NOVAS = 0`, `MODIF. = 0`, cobertura 100%.
7. Fixe a base:

```powershell
pwsh -NoProfile -File .\sync-check.ps1 -UpdateBaseline -Repo <nome>
```

8. Se quiser puxar o código upstream, faça agora (seção 10).

### 7.4 Se houver `Removidas`

Chaves removidas no upstream não exigem tradução, mas deixam traduções órfãs. O script
apenas reporta. A sessão deve:

- listar as chaves removidas e onde estavam;
- verificar se alguma referência de código ainda usa a chave;
- remover a entrada do locale **somente** após confirmação;
- nunca “recriar” a chave no EN para manter a tradução.

### 7.5 Se houver `Lacunas pt-BR`

Isso indica que a base tem chaves que o alvo pt-BR não possui. Pode ser:

- arquivo alvo ausente (ex.: um novo `strings_*.xml` ainda não traduzido);
- chave adicionada localmente no EN sem par no pt-BR;
- modelo delta+inherited inconsistente (torbox-app).

Não avance o baseline antes de resolver. O prompt do projeto inclui a verificação de
paridade.

---

## 8. Prompts exatos de Delta Update

Os prompts abaixo são para **sessões isoladas**, uma por repositório. Eles assumem que
a sessão começa na raiz do workspace
`C:\Users\Administrator\Documents\02-projetos\opensource-ptbr`.

Regras comuns embutidas em todos:

- ler o `AGENTS.md` do projeto antes de traduzir;
- confirmar o delta no `git diff`, não confiar só no relatório;
- traduzir **somente** `added`/`modified`;
- não reescrever chaves fora do delta;
- preservar placeholders, ordem, indentação, EOL, BOM e comentários;
- não commitar sem autorização explícita;
- entregar handoff e `git diff --stat`.

### 8.1 better-lyrics

```text
Você está na sessão isolada do repositório better-lyrics, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\better-lyrics.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia better-lyrics\AGENTS.md e AGENTS.upstream.md. Em conflito de estilo, o
   AGENTS.md do projeto vence este prompt; em build/CI, o AGENTS.upstream.md vence.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo better-lyrics -Json
   Leia repos[0]. Se pending = 0, pare e responda "nada a traduzir".
   Anote baseCommit, upstreamCommit, files[].added/modified/removed.

2) Confirme o delta no Git:
   git -C better-lyrics diff --unified=3 <baseCommit>..<upstreamCommit> -- _locales/en/messages.json
   Se o diff não bater com o JSON, pare e reporte a divergência.

3) Traduza apenas as chaves de added/modified em:
   _locales/pt_BR/messages.json
   Regras do projeto:
   - 643 chaves; mantenha a ordem e a indentação de 2 espaços do EN.
   - Preserve byte a byte $PLACEHOLDER$, {0}, %s, URLs, nomes de formato e marcas
     (YouTube Music, Spotify, Apple Music etc.).
   - Rótulo de opção <= 32 caracteres; descrição <= 120; descrição da store <= 132.
   - Caixa de frase, ação no infinitivo, sem ponto final em botão.
   - Nada de HTML/markdown novo em string que não tinha.
   - Não edite src/core/generated/locales.ts à mão.

4) Valide:
   npm run generate:locales
   npm run typecheck
   npm run check:i18n-brand
   npm run lint
   [xml] não se aplica; valide o JSON com parser nativo.

5) Entregue a tabela de handoff:
   | chave | EN | pt-BR escolhido | evidência (arquivo:linha ou plataforma) | alternativa rejeitada | motivo |
   Mostre git diff --stat e confirme que só as chaves do delta mudaram.

6) Não faça commit sem autorização explícita nesta sessão. Se autorizado, commite
   apenas _locales/pt_BR/messages.json e src/core/generated/locales.ts (gerado), com
   mensagem "i18n(pt-BR): sync upstream delta (better-lyrics)".
```

### 8.2 BitChord

```text
Você está na sessão isolada do repositório BitChord, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\BitChord.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia BitChord\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo BitChord -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit, upstreamCommit
   e os arquivos com delta.

2) Confirme o delta:
   git -C BitChord diff --unified=3 <baseCommit>..<upstreamCommit> -- app/src/main/res/values/strings.xml sharedUi/src/commonMain/composeResources/values/strings.xml wearos/src/main/res/values/strings.xml
   Se não bater com o JSON, pare e reporte.

3) Traduza apenas o delta nos alvos correspondentes:
   app/src/main/res/values-pt/strings.xml
   sharedUi/src/commonMain/composeResources/values-pt/strings.xml
   wearos/src/main/res/values-pt/strings.xml
   Regras do projeto:
   - O alvo é values-pt. NÃO crie values-pt-rBR e não altere values-pt-rBR.
   - Mantenha name, ordem dos elementos e comentários <!-- --> do EN.
   - Preserve %1$s, %2$d, %%, %d, \', &amp;, <, > e o número/ordem dos argumentos.
   - <plurals>: mesmas quantity (one/other) e mesmo número de itens.
   - <string-array>: mesmo número de <item>, na mesma ordem.
   - As 32 chaves translatable="false" do app entram verbatim, com atributo.
   - As 90 chaves duplicadas app<->sharedUi precisam ter texto idêntico byte a byte.
     Se a chave do delta existir nos dois catálogos, traduza nos dois.
   - UTF-8 sem BOM, CRLF.
   - Jargão de áudio conforme AGENTS.md (Lossless, bit-perfect, DAC, LUFS, BPM etc.).

4) Valide:
   [xml](Get-Content -Raw 'sharedUi/src/commonMain/composeResources/values-pt/strings.xml') | Out-Null
   [xml](Get-Content -Raw 'app/src/main/res/values-pt/strings.xml') | Out-Null
   [xml](Get-Content -Raw 'wearos/src/main/res/values-pt/strings.xml') | Out-Null
   Se o SDK Android estiver disponível:
   ./gradlew :sharedUi:compileDebugKotlinAndroid :app:processDebugResources :wearos:assembleDebug

5) Entregue handoff: chave | EN | pt-BR escolhido | faixa | evidência |
   alternativa rejeitada | motivo. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas os três
   values-pt/strings.xml com "i18n(pt-BR): sync upstream delta (BitChord)".
```

### 8.3 DNSToggle

```text
Você está na sessão isolada do repositório DNSToggle, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\DNSToggle.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia DNSToggle\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo DNSToggle -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit e upstreamCommit.

2) Confirme o delta:
   git -C DNSToggle diff --unified=3 <baseCommit>..<upstreamCommit> -- app/src/main/res/values/strings.xml
   Se não bater com o JSON, pare e reporte.

3) Traduza apenas o delta em:
   app/src/main/res/values-pt-rBR/strings.xml
   Regras do projeto:
   - app_name é translatable="false": copie verbatim "DNS Toggle", sem traduzir.
   - Mantenha a ordem das chaves e os comentários do EN.
   - Preserve %1$s, %s, %d, %1$d, \", \n, &amp; e \' exatamente.
   - Vocabulário do Android pt-BR: DNS privado, nome do host, Configurações rápidas,
     bloco, perfil de Wi-Fi, nome da rede, Desligado, Desativado, Automático.
   - Untranslatable iguais: Shizuku, ADB, Fastlane, ChromeOS, Android Keystore.
   - Limites: rótulo de opção <= 30; atalho curto <= 10; atalho longo <= 25;
     selo do seletor <= 15; ajuda <= 3 frases.
   - UTF-8 sem BOM, CRLF, tabs.

4) Valide:
   [xml](Get-Content -Raw 'app/src/main/res/values-pt-rBR/strings.xml') | Out-Null
   Se o Gradle estiver disponível:
   ./gradlew checkFastlaneMetadataLengths
   ./gradlew :app:assembleDebug
   Observação: o script cobre strings.xml, não fastlane/metadata. Se o upstream também
   mudou a ficha da loja, confira manualmente os limites de título (<= 30 na prática),
   descrição curta (<= 80), longa (<= 3700) e changelog (<= 500).

5) Entregue handoff: chave | EN | pt-BR escolhido | termo do Android equivalente |
   evidência | risco se ambíguo. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas
   app/src/main/res/values-pt-rBR/strings.xml com
   "i18n(pt-BR): sync upstream delta (DNSToggle)".
```

### 8.4 NuvioMobile

```text
Você está na sessão isolada do repositório NuvioMobile, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\NuvioMobile.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia NuvioMobile\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo NuvioMobile -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit e upstreamCommit.

2) Confirme o delta:
   git -C NuvioMobile diff --unified=3 <baseCommit>..<upstreamCommit> -- composeApp/src/commonMain/composeResources/values/
   O script cobre os 8 arquivos: strings.xml, autosync_strings.xml,
   autosync_toast_strings.xml, strings_mdblist.xml, strings_party.xml,
   strings_pip.xml, strings_ratings.xml, strings_servers.xml.
   Se o diff não bater com o JSON, pare e reporte.

3) Traduza apenas o delta nos arquivos-alvo correspondentes em:
   composeApp/src/commonMain/composeResources/values-pt-rBR/
   Regras do projeto:
   - values-pt (variante não-brasileira) NÃO é fonte nem alvo. Não toque nela.
   - Não traduza chave isolada de status: reconstrua a família/eixo
     (movie_status_*, show_status_*, temporada/episódio) antes de escolher o termo.
   - Preserve %1$s, %1$d, &amp;, \', nomes de campo de API (tmdb_id, imdb_id).
   - Marcas: Nuvio TV, Trakt TV, MDBList, Bingers não se traduzem.
   - Limites: badge/chip <= 14; rótulo de seção <= 32; descrição <= 100.
   - Caixa de frase; ação no infinitivo; estado no particípio/adjetivo, sem gerúndio.
   - Nenhuma chave nova sem par no values/; nenhuma string de UI em Kotlin.

4) Valide cada arquivo alterado:
   [xml](Get-Content -Raw 'composeApp/src/commonMain/composeResources/values-pt-rBR/<arquivo>.xml') | Out-Null
   Se o SDK estiver disponível:
   ./gradlew :composeApp:compileDebugKotlinAndroid

5) Entregue handoff: chave | EN | família/eixo inferido | pt-BR escolhido |
   evidência | alternativa rejeitada | motivo. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas os arquivos
   alterados em values-pt-rBR/ com "i18n(pt-BR): sync upstream delta (NuvioMobile)".
   Se o upstream adicionou um arquivo novo, ele também entra no commit.
```

### 8.5 TizenTube

```text
Você está na sessão isolada do repositório TizenTube, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\TizenTube.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia TizenTube\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo TizenTube -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit e upstreamCommit.

2) Confirme o delta:
   git -C TizenTube diff --unified=3 <baseCommit>..<upstreamCommit> -- mods/translations/resources/en.json
   Se não bater com o JSON, pare e reporte.

3) Traduza apenas o delta em:
   mods/translations/resources/pt-BR.json
   Regras do projeto:
   - JSON aninhado em 8 seções; preserve a estrutura e a ordem das chaves do en.json.
   - Paridade obrigatória com en.json; __contributors não se traduz.
   - Preserve placeholders {{name}}, {{count}}, {{segment}} e marcação.
   - Não insira \n manual em rótulo; o layout de TV decide a quebra.
   - Limites por slot (AGENTS.md §5): transporte <= 14; item de menu de vídeo <= 24;
     linha de configuração <= 40; toast <= 60; título de overlay <= 28;
     nome de segmento <= 24.
   - Vocabulário de D-pad: selecione, pressione, navegue, escolha, abra, pule;
     nunca clique/toque/arraste.
   - Marcas: YouTube, SponsorBlock, Tizen, Samsung, PiP, QR não se traduzem.
   - i18nResources.js e language-names.js precisam continuar ES5 válidos; só mexa
     neles se o delta exigir registro de locale (normalmente não exige).

4) Valide:
   node --check mods/translations/i18nResources.js
   npm run build    # após npm install, se o ambiente permitir
   Confirme paridade de chaves com o en.json e JSON válido.

5) Entregue handoff: seção | chave | EN | pt-BR escolhido | limites (slot) |
   evidência | mudou o existente? por quê. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas
   mods/translations/resources/pt-BR.json (e i18nResources.js/language-names.js se
   estritamente necessário) com "i18n(pt-BR): sync upstream delta (TizenTube)".
```

### 8.6 torbox-app

```text
Você está na sessão isolada do repositório torbox-app, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\torbox-app.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia torbox-app\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo torbox-app -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit e upstreamCommit.

2) Confirme o delta:
   git -C torbox-app diff --unified=3 <baseCommit>..<upstreamCommit> -- src/i18n/messages/en.json
   Se não bater com o JSON, pare e reporte.

3) Traduza apenas o delta no modelo delta+inherited:
   - src/i18n/messages/pt-BR.json: só chaves cujo valor difere do inglês.
   - src/i18n/messages/inherited.json (locale pt-BR): chaves cujo pt-BR é
     intencionalmente idêntico ao inglês (marcas, siglas, unidades, URLs).
   Regras do projeto:
   - Exclua Admin.* e CustomViews.presets.* (não são traduzíveis).
   - NUNCA copie valor inglês para o delta; se for para manter igual, registre em
     inherited via `bun scripts/i18n.js translate --apply`, não à mão.
   - Se o EN de uma chave herdada mudou, a entrada antiga do inherited fica obsoleta:
     remova-a pela ferramenta e traduza/registre de novo.
   - ICU intacto: {count}, {name, plural, one {...} other {...}}, <strong>.
   - Não traduza chaves, namespaces, enums, campos de API (asset_id, download_state,
     torrent_id) nem rotas.
   - Terminologia fixada: upload (link/magnet) = Adicionar; upload de arquivo =
     Enviar/Envio; torrent/seed/peer/ratio/tracker/magnet/hash/ETA/Usenet/NZB/RSS/
     Airlock/stream/WebDL ficam; delete = Excluir; remove = Remover; cached = em cache;
     Pass Check = Ignorar verificação de cache.
   - Limites: botão <= 22; coluna <= 18; estado vazio <= 120.
   - Tipografia: … e “ ”, não ... nem aspas retas.
   - JSON UTF-8 sem BOM, LF, chaves ordenadas.

4) Valide:
   bun scripts/i18n.js verify
   bun run i18n:verify
   bun scripts/i18n.js translate --locale pt-BR   # fila deve ser {}
   bun run lint
   Em Windows com CRLF, se o validador reclamar de ordenação, rode uma vez
   `bun scripts/i18n.js sync` (normalização de EOL, conteúdo inalterado).

5) Entregue handoff: chave | EN | faixa (operação/interface) | pt-BR escolhido |
   evidência | alternativa rejeitada | motivo. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas
   src/i18n/messages/pt-BR.json e src/i18n/messages/inherited.json (e arquivos de
   registro estritamente necessários) com "i18n(pt-BR): sync upstream delta (torbox-app)".
```

### 8.7 ytdlnis

```text
Você está na sessão isolada do repositório ytdlnis, em
C:\Users\Administrator\Documents\02-projetos\opensource-ptbr\ytdlnis.
Objetivo: Delta Update pt-BR — traduzir SOMENTE as chaves novas/alteradas no upstream
desde a base, sem reescrever nenhuma tradução já validada.

0) Leia ytdlnis\AGENTS.md inteiro. Ele vence este prompt em caso de conflito.

1) Na raiz do workspace, rode:
   pwsh -NoProfile -File .\sync-check.ps1 -Repo ytdlnis -Json
   Se pending = 0, pare e responda "nada a traduzir". Anote baseCommit e upstreamCommit.

2) Confirme o delta:
   git -C ytdlnis diff --unified=3 <baseCommit>..<upstreamCommit> -- app/src/main/res/values/strings.xml app/src/main/res/values/arrays.xml
   Atenção: o upstream pode ter commits do Weblate que já alteraram
   values-pt-rBR/strings.xml. Não aceite a versão upstream cegamente; o delta de
   tradução é o do EN, e nossas decisões validadas têm prioridade.

3) Traduza apenas o delta em:
   app/src/main/res/values-pt-rBR/strings.xml
   app/src/main/res/values-pt-rBR/arrays.xml
   Regras do projeto:
   - values-pt (variante europeia) não é fonte para pt-BR; não toque nela.
   - Preserve flags, argumentos, padrões %(title)s, %(id)s, %(upload_date)s, nomes de
     extractor e chaves de preferência byte a byte.
   - Preserve %1$s, %1$d, %s, \', &amp;, <b>/<i>.
   - Pseudo-enums intocáveis: best_quality = Melhor qualidade,
     worst_quality = Pior qualidade, defaultValue = Padrão.
   - translatable="false": trendingPlaylist, unfound_file, ytdlp entram verbatim.
   - <plurals>: mantenha one/many/other conforme o pt-BR existente e o EN.
   - arrays.xml: 83 arrays espelhados; só countries e language_names traduzem nomes
     visíveis, na mesma ordem dos valores pareados; countries_values,
     language_codes, subtitle_langs, filename_templates, presets de FFmpeg e clientes
     do YouTube ficam byte a byte.
   - Limites: rótulo de preferência <= 30; summary <= 120; toast <= 60.
   - Vocabulário: queue = Fila (nunca Lista); embed = Incorporar; burn = Incrustar.

4) Valide:
   [xml](Get-Content -Raw 'app/src/main/res/values-pt-rBR/strings.xml') | Out-Null
   [xml](Get-Content -Raw 'app/src/main/res/values-pt-rBR/arrays.xml') | Out-Null
   Se o SDK estiver disponível:
   ./gradlew :app:assembleDebug

5) Entregue handoff: chave | EN | faixa (ferramenta/operação/interface) |
   pt-BR escolhido | evidência | alternativa rejeitada | motivo. Mostre git diff --stat.

6) Sem autorização explícita, não commite. Se autorizado, commite apenas
   app/src/main/res/values-pt-rBR/strings.xml e arrays.xml com
   "i18n(pt-BR): sync upstream delta (ytdlnis)".
```

---

## 9. Regras transversais (valem para os 7)

### 9.1 Escopo do delta

- Traduza **somente** chaves em `added` e `modified`.
- `removed`: apenas reporte; não apague tradução sem confirmação.
- Não “aproveite” para revisar, reformatar ou renomear chaves antigas.
- Se uma chave nova exigir decisão de terminologia que afeta chaves antigas, registre
  a inconsistência no handoff; não reescreva as antigas nesta sessão.

### 9.2 Preservação técnica

- Chaves, namespaces, ordem, indentação, EOL, BOM, comentários e aspas exatamente como
  o arquivo de destino (ou como o EN manda, quando o destino é espelho).
- Placeholders: `%1$s`, `%2$d`, `%s`, `{0}`, `{{name}}`, `{count, plural, ...}`,
  `$PLACEHOLDER$`, tags `<b>`/`<i>`/`<strong>`, `&amp;`, `\'`, `\n`.
- Nenhuma chave nova sem par no EN.
- Nenhuma string de UI criada em código Kotlin/JS.

### 9.3 Proteção do trabalho local

Proibido nesta rotina, sem autorização explícita:

```text
git checkout -- <arquivo>
git restore <arquivo>
git reset --hard
git clean -fd
git stash drop / git stash clear
git push --force
```

Se houver trabalho não commitado e você precisar puxar código, **commite primeiro**.
O `sync-check.ps1` não protege contra um comando destrutivo que você mesmo rodar.

### 9.4 Validação antes de concluir

Cada prompt tem gates próprios. Além deles:

- `git diff` deve mostrar **apenas** as chaves do delta.
- O JSON/XML do alvo deve parsear.
- A contagem de chaves do alvo deve bater com a do EN (exceto modelos delta+inherited
  e exceções documentadas no AGENTS.md de cada projeto).
- O check deve voltar com `pending = 0` e cobertura 100% para a base.

### 9.5 Commit

- Só depois de revisão e autorização.
- Apenas os arquivos de tradução do escopo (e gerados exigidos pelo projeto).
- Mensagem sugerida: `i18n(pt-BR): sync upstream delta (<repo>)`.
- Nunca inclua `.sync-baseline.json` no commit de um repositório; ele é um arquivo do
  workspace, não do projeto.

---

## 10. Sincronizar o código upstream (depois da tradução)

O script não faz merge. Quando quiser atualizar o código:

1. Confirme que as traduções do repositório estão commitadas.
2. Rode o check e fixe o baseline, se ainda não fixou.
3. Puxe o upstream:

```powershell
git -C <repo> pull --rebase origin <branch>
# ou, se preferir merge:
git -C <repo> merge origin/<branch>
```

4. Resolva conflitos em arquivos de locale com esta regra:
   - chaves já validadas por nós: **mantêm a nossa tradução**;
   - chaves novas do upstream: entram e serão traduzidas no próximo ciclo;
   - chaves removidas: saem, após conferir referências.
5. Rode o check novamente:

```powershell
pwsh -NoProfile -File .\sync-check.ps1 -Repo <repo>
```

6. Se `pending > 0`, o merge trouxe strings novas (ou o Weblate do upstream alterou o
   pt-BR). Rode o prompt do projeto.
7. Só então `-UpdateBaseline`.

### Risco específico do ytdlnis

O upstream ytdlnis recebe commits do Weblate que podem alterar diretamente
`values-pt-rBR/strings.xml`. Se você tiver trabalho local não commitado nesse arquivo,
o merge vai conflictuar. **Commite antes de puxar.** No conflito, não aceite o arquivo
upstream inteiro: compare chave a chave e preserve as decisões registradas no
`AGENTS.md` (Fila, Incorporar, Incrustar, pseudo-enums etc.).

---

## 11. Troubleshooting

| Sintoma | Causa provável | Ação |
|---|---|---|
| `Git não encontrado no PATH` | Git Desktop sem PATH | Instale Git for Windows ou ajuste o PATH |
| `Program 'pwsh.exe' failed to run ... pipe ... denied` | Execução dentro de sandbox que bloqueia pipes nomeados | Rode o script em terminal normal; ele já evita pipes no Git |
| `git fetch falhou` | Rede, proxy, SSL ou credencial | Veja a mensagem em `FALHAS DE FETCH`; o script continua com refs locais |
| Erro de SSL/certificado | Backend OpenSSL x proxy corporativo | Teste `git -c http.sslBackend=schannel fetch origin`; ajuste proxy |
| `Sem remoto` | Branch sem upstream | `git -C <repo> branch --set-upstream-to=origin/<branch>` |
| Baseline aponta commit inexistente | Force-push/clone novo | Rode `-UpdateBaseline` após conferir o delta |
| `Lacunas pt-BR` em um arquivo novo | Alvo ainda não criado | Traduza o arquivo e valide a paridade |
| Cobertura cai após merge | Upstream alterou o alvo (Weblate) | Revisar conflito; não aceitar upstream cego |
| `values-pt` alterado por engano | Alvo errado (BitChord/Nuvio/ytdlnis) | Reverta a alteração; o alvo correto está na seção 2 |
| Validador do torbox reclama de ordenação | CRLF no checkout Windows | `bun scripts/i18n.js sync` (normaliza EOL) |
| `-UpdateBaseline` recusa | Ainda há pendências ou lacunas | Traduza, valide e commite; ou use `-Force` conscientemente |

---

## 12. Estado no momento da criação deste guia

**Diagnóstico de 2026-11-12 (após `fetch` dos 7 remotos):**

| Projeto | Branch | HEAD | Remoto | Estado | Novas | Modif. | Cobertura | Local |
|---|---|---|---|---|---|---|---|---|
| better-lyrics | master | d9752b9a | ↑2 ↓6 | Atualizado | 0 | 0 | 100,0% | limpo |
| BitChord | main | acf219a7 | = | Atualizado | 0 | 0 | 100,0% | 3 alt. |
| DNSToggle | main | e23462f | = | Atualizado | 0 | 0 | 100,0% | 5 alt. |
| NuvioMobile | cmp-rewrite | 83f07d4c | ↓27 | Novas strings | 9 | 1 | 100,0% | 7 alt. |
| TizenTube | main | f99945a | = | Atualizado | 0 | 0 | 100,0% | 5 alt. |
| torbox-app | main | e241f40d | = | Atualizado | 0 | 0 | 100,0% | 15 alt. |
| ytdlnis | main | d20f6a83 | ↓21 | Novas strings | 7 | 0 | 100,0% | 4 alt. |

**Resumo:** 5 atualizados, 2 com novas strings, 0 removidas, 0 lacunas, 17 chaves
pendentes.

**Pendências concretas:**

- **NuvioMobile** (9 novas + 1 modificada, em `values/strings.xml`):
  - `player_error_source_invalid_content`
  - `player_error_stream_blocked`
  - `player_error_stream_expired`
  - `player_error_stream_rate_limited`
  - `player_error_stream_removed`
  - `player_error_stream_unavailable`
  - `player_error_unsupported_format`
  - `settings_playback_chapter_title`
  - `settings_playback_chapter_title_description`
  - modificada: `settings_playback_exo_chapters_description`
- **ytdlnis** (7 novas, em `values/strings.xml`):
  - `background`
  - `background_update_app`
  - `background_update_check`
  - `background_update_check_summary`
  - `background_update_check_types`
  - `background_update_packages`
  - `background_update_ytdlp`

**Observações importantes do estado:**

1. A cobertura de 100% confirma que as bases pt-BR estão completas em relação à base
   usada; as 17 chaves acima são novidades do upstream, não lacunas antigas.
2. **Seis repositórios têm trabalho não commitado** (BitChord, DNSToggle, NuvioMobile,
   TizenTube, torbox-app, ytdlnis). O script não toca nelas, mas **commite antes de
   puxar código upstream**.
3. better-lyrics está 2 commits à frente e 6 atrás, mas sem delta de strings: os 6
   commits upstream incluem bumps de dependência, uma feature de letras e um ajuste de
   performance, porém nenhum altera `_locales/en/messages.json` (diff vazio).
4. Não há `.sync-baseline.json` no workspace. O primeiro ciclo deve fixá-lo depois que
   as 17 chaves forem traduzidas e commitadas.

---

## 13. Checklist de manutenção

### A cada rodada

- [ ] `pwsh -NoProfile -File .\sync-check.ps1`
- [ ] Ler `PROTEÇÃO DO TRABALHO LOCAL` e commitar/stashar antes de puxar código
- [ ] Para cada `Novas strings`, abrir sessão isolada e usar o prompt da seção 8
- [ ] Revisar o diff e rodar os gates do projeto
- [ ] Commitar apenas os arquivos de tradução
- [ ] Rodar o check de novo (`pending = 0`, cobertura 100%)
- [ ] `-UpdateBaseline` para os repositórios concluídos

### Antes de um merge upstream

- [ ] Traduções commitadas
- [ ] Baseline fixado
- [ ] Conflitos de locale resolvidos a favor das decisões validadas
- [ ] Check pós-merge sem pendências e com cobertura 100%

### Periodicamente

- [ ] Revisar chaves removidas acumuladas
- [ ] Revisar termos novos registrados no handoff de cada projeto
- [ ] Atualizar este guia se um projeto mudar de estrutura de arquivos
- [ ] Conferir se o `sync-check.ps1` continua cobrindo os 8 arquivos do NuvioMobile,
      os 3 catálogos do BitChord e o modelo delta+inherited do torbox-app

---

## 14. Referências internas

- [`sync-check.ps1`](./sync-check.ps1) — diagnóstico
- [`better-lyrics/AGENTS.md`](./better-lyrics/AGENTS.md)
- [`BitChord/AGENTS.md`](./BitChord/AGENTS.md)
- [`DNSToggle/AGENTS.md`](./DNSToggle/AGENTS.md)
- [`NuvioMobile/AGENTS.md`](./NuvioMobile/AGENTS.md)
- [`TizenTube/AGENTS.md`](./TizenTube/AGENTS.md)
- [`torbox-app/AGENTS.md`](./torbox-app/AGENTS.md)
- [`ytdlnis/AGENTS.md`](./ytdlnis/AGENTS.md)

---

**Regra final:** se houver dúvida entre “traduzir mais uma coisinha” e “não tocar no
que já foi validado”, **não toque**. O Delta Sync existe para preservar o trabalho
validado, não para reabri-lo.
