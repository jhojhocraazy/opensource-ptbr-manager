<#
.SYNOPSIS
    Coleta as metricas da esteira de localizacao e materializa dashboard.json + README.md.

.DESCRIPTION
    Regua unica publicada: chaves do catalogo pt-BR do fork sobre chaves EN do upstream vivo.

    A contagem NAO e reimplementada neste arquivo. Ela e delegada ao
    .github/scripts/sync-check.ps1, executado com a base fixada no commit do upstream
    (baseKeys == upstreamKeys). Assim, missingKeys passa a ser a lacuna real do catalogo e a
    cobertura e traduzidas/EN, sem uma segunda definicao em paralelo. Qualquer divergencia
    entre a soma de upstreamKeys e baseKeys e tratada como estado DEGRADADO.

    O script nunca derruba o pipeline por falha de metrica: em erro de coleta ele grava o
    estado DEGRADADO, registra a nota e termina com codigo 0. Erro estrutural (marcadores
    ausentes no README) falha alto, porque ai o placar nao pode ser publicado com seguranca.

    Idempotencia: o conteudo do placar e resumido em um hash SHA-256. Se o hash nao mudou e o
    README ja corresponde ao render, nada e escrito e 'changed=false' e emitido. Isso evita um
    commit por execucao apenas para atualizar carimbo de tempo.

.PARAMETER Workspace
    Diretorio temporario (fora do checkout) que contem a pasta do projeto e recebe o
    .sync-baseline.json fixado no upstream.

.PARAMETER RepoPath
    Clone do fork. O working tree dele e o catalogo pt-BR medido.

.PARAMETER ManagerRoot
    Checkout do opensource-ptbr-manager, onde README.md e dashboard.json sao gravados.

.PARAMETER SyncCheckPath
    Caminho do sync-check.ps1. Padrao: .github/scripts/sync-check.ps1 sob ManagerRoot.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Workspace,
    [Parameter(Mandatory = $true)][string]$RepoPath,
    [Parameter(Mandatory = $true)][string]$ManagerRoot,
    [string]$SyncCheckPath = '',
    [string]$Fork = 'jhojhocraazy/NuvioMobile',
    [string]$Upstream = 'NuvioMedia/NuvioMobile',
    [string]$Branch = 'cmp-rewrite',
    [string]$ProjectName = 'NuvioMobile',
    [string]$Locale = 'pt-BR',
    [string]$ManagerRepo = 'jhojhocraazy/opensource-ptbr-manager'
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:PtBr = [System.Globalization.CultureInfo]::GetCultureInfo('pt-BR')
$script:Utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$script:Degradado = $false
$script:Notas = [System.Collections.Generic.List[string]]::new()

# ---------------------------------------------------------------------------
# Utilitarios
# ---------------------------------------------------------------------------

function Write-Utf8File {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content
    )
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    [System.IO.File]::WriteAllText($Path, $Content, $script:Utf8NoBom)
}

function Get-Icone {
    param([Parameter(Mandatory = $true)][int]$Code)
    return [char]::ConvertFromUtf32($Code)
}

function Format-HoraBr {
    param($Date)
    if ($null -eq $Date) { return 'nunca' }
    # Exibicao em GMT-3 (Brasilia/Tocantins). O Brasil nao observa horario de verao desde
    # 2019, entao o deslocamento fixo de -3h e exato. O dado tecnico (dashboard.json e o
    # atributo datetime do HTML) permanece em UTC/ISO 8601.
    return ([datetime]$Date).ToUniversalTime().AddHours(-3).ToString('yyyy-MM-dd HH:mm') + ' GMT-3'
}

function Format-Inteiro {
    param([int]$Valor)
    return $Valor.ToString('N0', $script:PtBr)
}

function Format-Percentual {
    param([double]$Valor)
    return $Valor.ToString('N1', $script:PtBr) + '%'
}

function Format-Status {
    param([string]$Valor)
    switch ($Valor) {
        'success' { return 'sucesso' }
        'failure' { return 'falha' }
        'cancelled' { return 'cancelado' }
        'skipped' { return 'ignorado' }
        'sem-execucao' { return 'sem execução' }
        default { return $Valor }
    }
}

function Add-Nota {
    param([Parameter(Mandatory = $true)][string]$Texto)
    $limpo = ($Texto -replace '\s+', ' ').Trim()
    if ($limpo -and -not $script:Notas.Contains($limpo)) { $script:Notas.Add($limpo) }
}

function Invoke-GhJson {
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [Parameter(Mandatory = $true)][string]$Rotulo,
        [switch]$Tolerante
    )
    try {
        $saida = & gh @Arguments 2>&1
        if ($LASTEXITCODE -ne 0) { throw (($saida | Out-String).Trim()) }
        $texto = ($saida | Out-String).Trim()
        if ([string]::IsNullOrWhiteSpace($texto)) { return $null }
        $inicio = $texto.IndexOfAny([char[]]@('{', '['))
        if ($inicio -lt 0) { return $null }
        return ($texto.Substring($inicio) | ConvertFrom-Json)
    }
    catch {
        if (-not $Tolerante) {
            $script:Degradado = $true
            Add-Nota ("{0}: {1}" -f $Rotulo, $_.Exception.Message)
        }
        return $null
    }
}

function Get-PerfilWorkflow {
    param(
        [Parameter(Mandatory = $true)][string]$Arquivo,
        [Parameter(Mandatory = $true)][string]$Rotulo,
        [switch]$Tolerante
    )
    $resposta = Invoke-GhJson -Arguments @('api', "repos/$ManagerRepo/actions/workflows/$Arquivo/runs?per_page=30") -Rotulo "runs $Rotulo" -Tolerante:$Tolerante
    $perfil = [ordered]@{
        nome                  = $Rotulo
        execucoes             = 0
        emAndamento           = $false
        ultimoNumero          = $null
        ultimoEvento          = ''
        ultimoStatus          = 'sem-execucao'
        ultimaEm              = $null
        duracaoSegundos       = $null
        sucessosConsecutivos  = 0
        falhasConsecutivas    = 0
        ultimaFalhaEm         = $null
        estado                = 'sem-dado'
    }
    if ($null -eq $resposta) { return $perfil }

    # Medir somente execucoes concluidas: quando o job roda, a execucao dona da cadeia
    # ainda esta em andamento e apareceria como 'in_progress', derrubando o placar para
    # amarelo em toda medicao.
    $brutas = @($resposta.workflow_runs)
    $perfil.execucoes = $brutas.Count
    $perfil.emAndamento = @($brutas | Where-Object { $_.status -ne 'completed' }).Count -gt 0
    $todas = @($brutas | Where-Object { $_.status -eq 'completed' })
    if ($todas.Count -eq 0) { return $perfil }

    $ultima = $todas[0]
    $perfil.ultimoNumero = [int]$ultima.run_number
    $perfil.ultimoEvento = [string]$ultima.event
    $perfil.ultimoStatus = [string]$ultima.conclusion
    if ([string]::IsNullOrWhiteSpace($perfil.ultimoStatus)) { $perfil.ultimoStatus = [string]$ultima.status }
    $perfil.ultimaEm = ([datetime]$ultima.created_at).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    if ($ultima.run_started_at -and $ultima.updated_at) {
        $perfil.duracaoSegundos = [int][Math]::Round((([datetime]$ultima.updated_at) - ([datetime]$ultima.run_started_at)).TotalSeconds)
    }

    foreach ($run in $todas) {
        if ($run.conclusion -eq 'success') { $perfil.sucessosConsecutivos++ } else { break }
    }
    foreach ($run in $todas) {
        if ($run.conclusion -eq 'failure') { $perfil.falhasConsecutivas++ } else { break }
    }
    $falha = $todas | Where-Object { $_.conclusion -eq 'failure' } | Select-Object -First 1
    if ($falha) { $perfil.ultimaFalhaEm = ([datetime]$falha.created_at).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }

    if ($ultima.conclusion -eq 'success' -and $perfil.falhasConsecutivas -eq 0) {
        $perfil.estado = 'verde'
    }
    elseif ($perfil.falhasConsecutivas -ge 2) {
        $perfil.estado = 'vermelho'
    }
    else {
        $perfil.estado = 'amarelo'
    }
    return $perfil
}

function Get-ContagemPr {
    param(
        [Parameter(Mandatory = $true)][string]$Repositorio,
        [Parameter(Mandatory = $true)][string]$Estado,
        [string]$Etiqueta = '',
        [string]$Autor = ''
    )
    $argumentos = @('pr', 'list', '--repo', $Repositorio, '--state', $Estado, '--json', 'number', '--limit', '500', '--jq', 'length')
    if (-not [string]::IsNullOrWhiteSpace($Etiqueta)) { $argumentos += @('--label', $Etiqueta) }
    if (-not [string]::IsNullOrWhiteSpace($Autor)) { $argumentos += @('--author', $Autor) }
    try {
        $saida = (& gh @argumentos 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0) { throw $saida }
        if ([string]::IsNullOrWhiteSpace($saida)) { return 0 }
        return [int]$saida
    }
    catch {
        $script:Degradado = $true
        Add-Nota ("pr list {0} {1}: {2}" -f $Repositorio, $Estado, $_.Exception.Message)
        return $null
    }
}

function Set-BlocoMarcado {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Texto,
        [Parameter(Mandatory = $true)][string]$Inicio,
        [Parameter(Mandatory = $true)][string]$Fim,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Corpo
    )
    $i = $Texto.IndexOf($Inicio, [System.StringComparison]::Ordinal)
    $j = $Texto.IndexOf($Fim, [System.StringComparison]::Ordinal)
    if ($i -lt 0 -or $j -lt 0 -or $j -le $i) {
        throw "marcadores ausentes ou fora de ordem: $Inicio / $Fim"
    }
    $corte = $i + $Inicio.Length
    $novo = $Texto.Substring(0, $corte) + "`n" + $Corpo.TrimEnd() + "`n" + $Texto.Substring($j)
    return $novo
}

function ConvertTo-HtmlText {
    param($Valor)
    if ($null -eq $Valor) { return '' }
    return [System.Net.WebUtility]::HtmlEncode([string]$Valor)
}

# Renderiza o site estatico (docs/index.html) a partir do dashboard.json ja gravado.
# Fonte unica: nunca le outra coisa. Sem dependencia externa, sem CDN, sem JS.
function New-DashboardHtml {
    param([Parameter(Mandatory = $true)]$Dados)

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $e = [string]$Dados.estadoGeral
    $classeGeral = switch ($e) { 'verde' { 'verde' } 'amarelo' { 'amarelo' } 'vermelho' { 'vermelho' } default { 'neutro' } }
    $textoGeral = switch ($e) { 'verde' { 'verde (ok)' } 'amarelo' { 'amarelo (atenção)' } 'vermelho' { 'vermelho (falha)' } default { $e } }

    $css = @(
        ':root{color-scheme:light dark;--bg:#f5f7fa;--fg:#14181f;--muted:#5b6472;--card:#ffffff;--line:#dfe3ea;--ok:#1f7a46;--warn:#8a5a00;--bad:#b3261e;--bar:#2f7d5c;}'
        '@media (prefers-color-scheme:dark){:root{--bg:#0f1318;--fg:#e8edf4;--muted:#9aa6b5;--card:#171c24;--line:#2a323d;--bar:#4caf7d;}}'
        '*{box-sizing:border-box;}'
        'body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.55 system-ui,-apple-system,"Segoe UI",Roboto,Helvetica,Arial,sans-serif;}'
        '.wrap{max-width:1080px;margin:0 auto;padding:0 20px;}'
        '.skip{position:absolute;left:-999px;top:0;background:var(--card);color:var(--fg);padding:10px 14px;border-radius:0 0 8px 0;}'
        '.skip:focus{left:0;z-index:50;}'
        'header.topo{border-bottom:1px solid var(--line);background:var(--card);padding:28px 0;}'
        '.eyebrow{margin:0;font-size:13px;letter-spacing:.12em;text-transform:uppercase;color:var(--muted);}'
        'h1{margin:6px 0 8px;font-size:clamp(26px,4vw,38px);line-height:1.15;}'
        '.sub{margin:0 0 10px;color:var(--muted);font-size:14px;}'
        '.estado{display:inline-flex;align-items:center;gap:8px;margin:0;padding:6px 12px;border:1px solid var(--line);border-radius:999px;background:var(--bg);}'
        '.dot{width:10px;height:10px;border-radius:50%;display:inline-block;}'
        '.dot.verde{background:var(--ok);}.dot.amarelo{background:var(--warn);}.dot.vermelho{background:var(--bad);}.dot.neutro{background:var(--muted);}'
        'main{padding:28px 0 48px;}'
        'section{margin-bottom:36px;}'
        'h2{font-size:20px;margin:0 0 14px;}'
        '.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px;}'
        '.card-head{display:flex;flex-wrap:wrap;justify-content:space-between;gap:8px;align-items:baseline;}'
        '.card-head h3{margin:0;font-size:18px;}'
        '.lang{font-size:12px;color:var(--muted);border:1px solid var(--line);border-radius:999px;padding:1px 8px;margin-left:6px;}'
        '.pct{margin:0;font-size:28px;font-weight:700;color:var(--bar);}'
        '.barra{height:12px;background:var(--bg);border:1px solid var(--line);border-radius:999px;overflow:hidden;margin:14px 0 10px;}'
        '.barra>span{display:block;height:100%;background:var(--bar);}'
        '.chaves{margin:0;color:var(--muted);font-size:14px;}'
        '.tabela-wrap{overflow-x:auto;}'
        'table{width:100%;border-collapse:collapse;background:var(--card);border:1px solid var(--line);border-radius:12px;font-size:14px;}'
        'caption{text-align:left;color:var(--muted);padding:0 0 8px;font-size:13px;}'
        'th,td{text-align:left;padding:10px 12px;border-bottom:1px solid var(--line);white-space:nowrap;}'
        'thead th{font-size:12px;letter-spacing:.04em;text-transform:uppercase;color:var(--muted);}'
        'tbody tr:last-child td,tbody tr:last-child th{border-bottom:none;}'
        'code{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:13px;}'
        'dl{display:grid;grid-template-columns:max-content 1fr;gap:6px 16px;margin:0;font-size:14px;}'
        'dt{color:var(--muted);}dd{margin:0;}'
        'a{color:inherit;}'
        'footer{border-top:1px solid var(--line);padding:18px 0;color:var(--muted);font-size:13px;}'
        'footer p{margin:0;}'
    ) -join "`n"

    $h = [System.Collections.Generic.List[string]]::new()
    $h.Add('<!DOCTYPE html>')
    $h.Add('<html lang="pt-BR">')
    $h.Add('<head>')
    $h.Add('<meta charset="utf-8">')
    $h.Add('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $h.Add('<meta name="color-scheme" content="light dark">')
    $h.Add('<title>Placar da esteira pt-BR — opensource-ptbr-manager</title>')
    $h.Add('<meta name="description" content="Placar ao vivo da localização pt-BR: cobertura de chaves, pull requests no upstream e saúde dos workflows.">')
    $h.Add('<style>')
    $h.Add($css)
    $h.Add('</style>')
    $h.Add('</head>')
    $h.Add('<body>')
    $h.Add('<a class="skip" href="#conteudo">Ir para o conteúdo principal</a>')
    $h.Add('<header class="topo">')
    $h.Add('  <div class="wrap">')
    $h.Add('    <p class="eyebrow">opensource-ptbr-manager</p>')
    $h.Add('    <h1>Placar da esteira pt-BR</h1>')
    $isoMedido = ''
    try { $isoMedido = ([datetime]$Dados.medidoEm).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } catch { $isoMedido = '' }
    $h.Add(('    <p class="sub">Medição de <time datetime="{0}">{1}</time> · Régua: {2}</p>' -f `
        (ConvertTo-HtmlText $isoMedido), (ConvertTo-HtmlText (Format-HoraBr $Dados.medidoEm)), (ConvertTo-HtmlText $Dados.regua)))
    $h.Add(('    <p class="estado"><span class="dot {0}" aria-hidden="true"></span> <strong>{1}</strong></p>' -f $classeGeral, (ConvertTo-HtmlText $textoGeral)))
    $h.Add('  </div>')
    $h.Add('</header>')
    $h.Add('<main id="conteudo" class="wrap">')

    $h.Add('  <section aria-labelledby="titulo-cobertura">')
    $h.Add('    <h2 id="titulo-cobertura">Cobertura</h2>')
    foreach ($p in @($Dados.projetos)) {
        $cobertura = [double]$p.chaves.cobertura
        $valor = [Math]::Round([Math]::Max(0.0, [Math]::Min(100.0, $cobertura)), 1)
        $largura = $valor.ToString('0.#', $inv)
        $en = Format-Inteiro ([int]$p.chaves.en)
        $trad = Format-Inteiro ([int]$p.chaves.traduzidas)
        $lac = Format-Inteiro ([int]$p.chaves.lacunas)
        $orf = Format-Inteiro ([int]$p.chaves.orfas)
        $arq = Format-Inteiro ([int]$p.chaves.arquivos)
        $pct = Format-Percentual $cobertura
        $nome = ConvertTo-HtmlText $p.nome
        $h.Add('    <div class="card">')
        $h.Add(('      <div class="card-head"><h3>{0} <span class="lang">{1}</span></h3><p class="pct">{2}</p></div>' -f $nome, (ConvertTo-HtmlText $p.idioma), $pct))
        $h.Add(('      <div class="barra" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="{0}" aria-label="Cobertura de {1}: {2}"><span style="width:{0}%"></span></div>' -f $largura, $nome, $pct))
        $h.Add(('      <p class="chaves">{0} de {1} chaves traduzidas · {2} lacunas · {3} órfãs · {4} arquivos</p>' -f $trad, $en, $lac, $orf, $arq))
        $h.Add('    </div>')
    }
    $h.Add('  </section>')

    $h.Add('  <section aria-labelledby="titulo-prs">')
    $h.Add('    <h2 id="titulo-prs">Pull requests</h2>')
    $h.Add('    <div class="tabela-wrap">')
    $h.Add('      <table>')
    $h.Add('        <caption>PRs no repositório oficial e fila de revisão no fork.</caption>')
    $h.Add('        <thead><tr><th scope="col">Projeto</th><th scope="col">Abertas (oficial)</th><th scope="col">Mescladas (oficial)</th><th scope="col">Fila i18n-batch (fork)</th></tr></thead>')
    $h.Add('        <tbody>')
    foreach ($p in @($Dados.projetos)) {
        $h.Add(('          <tr><th scope="row">{0}</th><td>{1}</td><td>{2}</td><td>{3}</td></tr>' -f `
            (ConvertTo-HtmlText $p.nome), (Format-Inteiro ([int]$p.prs.oficialAbertas)), `
            (Format-Inteiro ([int]$p.prs.oficialMescladas)), (Format-Inteiro ([int]$p.prs.forkAbertas))))
    }
    $h.Add('        </tbody>')
    $h.Add('      </table>')
    $h.Add('    </div>')
    $h.Add('  </section>')

    $h.Add('  <section aria-labelledby="titulo-saude">')
    $h.Add('    <h2 id="titulo-saude">Saúde dos workflows</h2>')
    $h.Add('    <div class="tabela-wrap">')
    $h.Add('      <table>')
    $h.Add('        <caption>Considera apenas execuções concluídas.</caption>')
    $h.Add('        <thead><tr><th scope="col">Workflow</th><th scope="col">Execução</th><th scope="col">Evento</th><th scope="col">Resultado</th><th scope="col">Duração</th><th scope="col">Sucessos seguidos</th><th scope="col">Última falha</th><th scope="col">Estado</th></tr></thead>')
    $h.Add('        <tbody>')
    foreach ($nomeWf in @('sync', 'upstream', 'watchdog')) {
        $propriedade = $Dados.esteira.PSObject.Properties[$nomeWf]
        if ($null -eq $propriedade) { continue }
        $w = $propriedade.Value
        $estadoW = [string]$w.estado
        $classeW = switch ($estadoW) { 'verde' { 'verde' } 'amarelo' { 'amarelo' } 'vermelho' { 'vermelho' } default { 'neutro' } }
        $textoW = switch ($estadoW) { 'verde' { 'verde (ok)' } 'amarelo' { 'amarelo (atenção)' } 'vermelho' { 'vermelho (falha)' } default { $estadoW } }
        $numero = if ($null -eq $w.ultimoNumero) { '—' } else { '#' + [string]$w.ultimoNumero }
        $duracao = if ($null -eq $w.duracaoSegundos) { '—' } else { ([string]$w.duracaoSegundos) + 's' }
        $evento = if ([string]::IsNullOrWhiteSpace([string]$w.ultimoEvento)) { '—' } else { [string]$w.ultimoEvento }
        $h.Add(('          <tr><th scope="row">{0}</th><td>{1}</td><td><code>{2}</code></td><td>{3}</td><td>{4}</td><td>{5}</td><td>{6}</td><td><span class="dot {7}" aria-hidden="true"></span> {8}</td></tr>' -f `
            (ConvertTo-HtmlText $w.nome), $numero, (ConvertTo-HtmlText $evento), (ConvertTo-HtmlText (Format-Status ([string]$w.ultimoStatus))), `
            $duracao, [string]$w.sucessosConsecutivos, (ConvertTo-HtmlText (Format-HoraBr $w.ultimaFalhaEm)), $classeW, (ConvertTo-HtmlText $textoW)))
    }
    $h.Add('        </tbody>')
    $h.Add('      </table>')
    $h.Add('    </div>')
    $h.Add('  </section>')

    $h.Add('  <section aria-labelledby="titulo-detalhes">')
    $h.Add('    <h2 id="titulo-detalhes">Detalhes da medição</h2>')
    $h.Add('    <div class="card">')
    $h.Add('      <dl>')
    $h.Add(('        <dt>Repositório</dt><dd><a href="https://github.com/{0}">{0}</a></dd>' -f (ConvertTo-HtmlText $Dados.manager)))
    $h.Add(('        <dt>Medido em</dt><dd>{0}</dd>' -f (ConvertTo-HtmlText (Format-HoraBr $Dados.medidoEm))))
    $h.Add(('        <dt>Fonte</dt><dd><code>{0}</code></dd>' -f (ConvertTo-HtmlText $Dados.fonte)))
    $h.Add(('        <dt>Regra</dt><dd>{0}</dd>' -f (ConvertTo-HtmlText $Dados.regua)))
    $hashCurto = if ([string]::IsNullOrWhiteSpace([string]$Dados.conteudoHash)) { '—' } else { ([string]$Dados.conteudoHash).Substring(0, [Math]::Min(12, ([string]$Dados.conteudoHash).Length)) + '…' }
    $h.Add(('        <dt>Conteúdo</dt><dd><code>{0}</code></dd>' -f (ConvertTo-HtmlText $hashCurto)))
    if ($Dados.degradado -eq $true) {
        $h.Add(('        <dt>Aviso</dt><dd>Estado degradado: {0}</dd>' -f (ConvertTo-HtmlText (@($Dados.notas) -join ' | '))))
    }
    $h.Add('      </dl>')
    $h.Add('    </div>')
    $h.Add('  </section>')

    $h.Add('</main>')
    $h.Add('<footer class="wrap">')
    $h.Add(('  <p>Gerado por <code>.github/scripts/dashboard.ps1</code> a partir de <code>dashboard.json</code>. <a href="https://github.com/{0}">github.com/{0}</a></p>' -f (ConvertTo-HtmlText $Dados.manager)))
    $h.Add('</footer>')
    $h.Add('</body>')
    $h.Add('</html>')
    return ($h -join "`n") + "`n"
}

# ---------------------------------------------------------------------------
# Coleta
# ---------------------------------------------------------------------------

if ([string]::IsNullOrWhiteSpace($SyncCheckPath)) {
    $SyncCheckPath = Join-Path $ManagerRoot '.github/scripts/sync-check.ps1'
}
$SyncCheckPath = (Resolve-Path -LiteralPath $SyncCheckPath).Path
$ManagerRoot = (Resolve-Path -LiteralPath $ManagerRoot).Path
$Workspace = (Resolve-Path -LiteralPath $Workspace).Path

$dirProjeto = Join-Path $Workspace $ProjectName
if (-not (Test-Path -LiteralPath $dirProjeto -PathType Container)) {
    throw "projeto ausente no workspace: $dirProjeto"
}

Write-Host "== dashboard: fixando a base no EN vivo do upstream =="
$upstreamSha = (& git -C $RepoPath rev-parse "upstream/$Branch" 2>&1 | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($upstreamSha) -or $upstreamSha.Length -lt 7) {
    throw "nao foi possivel resolver upstream/$Branch em $RepoPath"
}
$forkSha = (& git -C $RepoPath rev-parse 'HEAD' 2>&1 | Out-String).Trim()
Write-Host "fork=$forkSha"
Write-Host "upstream=$upstreamSha"

$baseline = [ordered]@{
    schemaVersion = 1
    updatedAt     = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    repos         = [ordered]@{
        $ProjectName = [ordered]@{
            baseCommit  = $upstreamSha
            upstreamRef = "upstream/$Branch"
            updatedAt   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
            note        = 'Regua do dashboard: base fixada no EN vivo do upstream'
        }
    }
}
Write-Utf8File -Path (Join-Path $Workspace '.sync-baseline.json') -Content (($baseline | ConvertTo-Json -Depth 8) + "`n")

Write-Host "== dashboard: medindo com sync-check.ps1 =="
$bruto = & pwsh -NoProfile -File $SyncCheckPath -Root $Workspace -Repo $ProjectName -ReadOnly -Json 2>$null | Out-String
$inicioJson = $bruto.IndexOf('{')
if ($inicioJson -lt 0) {
    $script:Degradado = $true
    Add-Nota 'sync-check.ps1 nao devolveu JSON'
    $sc = $null
}
else {
    try { $sc = $bruto.Substring($inicioJson) | ConvertFrom-Json }
    catch {
        $script:Degradado = $true
        Add-Nota ("sync-check JSON ilegivel: {0}" -f $_.Exception.Message)
        $sc = $null
    }
}

$enTotal = 0
$lacunas = 0
$orfas = 0
$traduzidas = 0
$cobertura = 0.0
$arquivos = 0
if ($null -ne $sc -and @($sc.repos).Count -gt 0) {
    $repo = @($sc.repos)[0]
    $listaArquivos = @($repo.files)
    $arquivos = $listaArquivos.Count
    foreach ($arquivo in $listaArquivos) { $enTotal += [int]$arquivo.upstreamKeys }
    $lacunas = [int]$repo.missingKeys
    $orfas = [int]$repo.extraKeys
    $traduzidas = [Math]::Max(0, $enTotal - $lacunas)
    if ($enTotal -gt 0) {
        $cobertura = [Math]::Round(($traduzidas / $enTotal) * 100.0, 1)
    }
    if ([int]$repo.baseKeys -ne $enTotal) {
        $script:Degradado = $true
        Add-Nota ("divergencia de regua: baseKeys={0} upstreamKeys={1}" -f $repo.baseKeys, $enTotal)
    }
    if ([Math]::Abs([double]$repo.coveragePercent - $cobertura) -gt 0.05) {
        $script:Degradado = $true
        Add-Nota ("divergencia de cobertura: sync-check={0} dashboard={1}" -f $repo.coveragePercent, $cobertura)
    }
}
else {
    $script:Degradado = $true
}

Write-Host "== dashboard: coletando fila de PRs e saude dos workflows =="
$prForkAbertas = Get-ContagemPr -Repositorio $Fork -Estado 'open' -Etiqueta 'i18n-batch'
$prForkMescladas = Get-ContagemPr -Repositorio $Fork -Estado 'merged' -Etiqueta 'i18n-batch'
$prOficialAbertas = Get-ContagemPr -Repositorio $Upstream -Estado 'open' -Autor ($Fork.Split('/')[0])
$prOficialMescladas = Get-ContagemPr -Repositorio $Upstream -Estado 'merged' -Autor ($Fork.Split('/')[0])

$perfilSync = Get-PerfilWorkflow -Arquivo 'nuvio-sync.yml' -Rotulo 'sync'
$perfilUpstream = Get-PerfilWorkflow -Arquivo 'nuvio-upstream.yml' -Rotulo 'upstream'
$perfilWatchdog = Get-PerfilWorkflow -Arquivo 'watchdog.yml' -Rotulo 'watchdog' -Tolerante

$estadoGeral = 'verde'
foreach ($perfil in @($perfilSync, $perfilUpstream, $perfilWatchdog)) {
    if ($perfil.estado -eq 'sem-dado') { continue }
    if ($perfil.estado -eq 'vermelho') { $estadoGeral = 'vermelho' }
    elseif ($perfil.estado -eq 'amarelo' -and $estadoGeral -eq 'verde') { $estadoGeral = 'amarelo' }
}
if ($script:Degradado) { $estadoGeral = 'amarelo' }

# ---------------------------------------------------------------------------
# dashboard.json
# ---------------------------------------------------------------------------

$projeto = [ordered]@{
    nome        = $ProjectName
    idioma      = $Locale
    fork        = $Fork
    upstream    = $Upstream
    branch      = $Branch
    forkCommit  = $forkSha
    upstreamCommit = $upstreamSha
    chaves      = [ordered]@{
        en          = $enTotal
        traduzidas  = $traduzidas
        cobertura   = $cobertura
        lacunas     = $lacunas
        orfas       = $orfas
        arquivos    = $arquivos
    }
    prs         = [ordered]@{
        forkAbertas      = $prForkAbertas
        forkMescladas    = $prForkMescladas
        oficialAbertas   = $prOficialAbertas
        oficialMescladas = $prOficialMescladas
    }
    ultimaSincronizacao = $perfilSync.ultimaEm
}

$esteira = [ordered]@{
    sync     = $perfilSync
    upstream = $perfilUpstream
    watchdog = $perfilWatchdog
}

$metricas = [ordered]@{
    schemaVersion = 1
    regua         = 'chaves_EN_presentes_em_ptBR / chaves_EN (EN do upstream vivo x catalogo pt-BR do fork)'
    fonte         = 'sync-check.ps1 -ReadOnly -Json + gh api'
    manager       = $ManagerRepo
    estadoGeral   = $estadoGeral
    degradado     = [bool]$script:Degradado
    notas         = @($script:Notas)
    projetos      = @($projeto)
    esteira       = $esteira
}

$canonico = $metricas | ConvertTo-Json -Depth 10 -Compress
$sha = [System.Security.Cryptography.SHA256]::Create()
$hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($canonico))
$hash = -join ($hashBytes | ForEach-Object { $_.ToString('x2') })

$caminhoJson = Join-Path $ManagerRoot 'dashboard.json'
$anterior = $null
if (Test-Path -LiteralPath $caminhoJson) {
    try { $anterior = [System.IO.File]::ReadAllText($caminhoJson) | ConvertFrom-Json } catch { $anterior = $null }
}

$mudouJson = $true
if ($null -ne $anterior -and $anterior.conteudoHash -eq $hash) { $mudouJson = $false }

$saida = [ordered]@{
    schemaVersion = 1
    medidoEm      = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    conteudoHash  = $hash
}
foreach ($chave in $metricas.Keys) { $saida[$chave] = $metricas[$chave] }

# ---------------------------------------------------------------------------
# README.md (render dos blocos marcados)
# ---------------------------------------------------------------------------

$icone = switch ($estadoGeral) {
    'verde' { Get-Icone 0x1F7E2 }
    'amarelo' { Get-Icone 0x1F7E1 }
    default { Get-Icone 0x1F534 }
}
$rotulo = switch ($estadoGeral) {
    'verde' { 'verde (ok)' }
    'amarelo' { 'amarelo (atenção)' }
    default { 'vermelho (falha)' }
}
if ($null -eq $prForkAbertas) { $prForkAbertas = 0 }
if ($null -eq $prForkMescladas) { $prForkMescladas = 0 }
if ($null -eq $prOficialAbertas) { $prOficialAbertas = 0 }
if ($null -eq $prOficialMescladas) { $prOficialMescladas = 0 }

$linhasPlacar = @(
    '| Projeto | Idioma | Chaves | Cobertura | Lacunas | Órfãs | PRs abertas (oficial) | PRs mescladas (oficial) | Última sync | Saúde |'
    '|---|---|---|---|---|---|---|---|---|---|'
    ('| {0} | {1} | {2} / {3} | {4} | {5} | {6} | {7} | {8} | {9} | {10} {11} |' -f `
        $ProjectName, $Locale, (Format-Inteiro $traduzidas), (Format-Inteiro $enTotal), `
        (Format-Percentual $cobertura), (Format-Inteiro $lacunas), (Format-Inteiro $orfas), `
        (Format-Inteiro $prOficialAbertas), (Format-Inteiro $prOficialMescladas), `
        (Format-HoraBr $perfilSync.ultimaEm), $icone, $rotulo)
)

function Format-LinhaEsteira {
    param($Perfil)
    if ($null -eq $Perfil.ultimoNumero) {
        return ('- `{0}`: ainda sem execução registrada' -f $Perfil.nome)
    }
    $duracao = if ($null -ne $Perfil.duracaoSegundos) { ('{0}s' -f $Perfil.duracaoSegundos) } else { 'duração n/d' }
    return ('- `{0}`: execução #{1} via `{2}` — **{3}** — {4} — {5}' -f `
            $Perfil.nome, $Perfil.ultimoNumero, $Perfil.ultimoEvento, (Format-Status $Perfil.ultimoStatus), $duracao, (Format-HoraBr $Perfil.ultimaEm))
}

$linhasEsteira = @(
    (Format-LinhaEsteira $perfilSync)
    (Format-LinhaEsteira $perfilUpstream)
    (Format-LinhaEsteira $perfilWatchdog)
    ('- Sucessos consecutivos do `sync`: **{0}**' -f $perfilSync.sucessosConsecutivos)
    ('- Última falha registrada: {0}' -f (Format-HoraBr $perfilSync.ultimaFalhaEm))
    ('- Fila `i18n-batch` aberta no fork: **{0}** PR(s)' -f $prForkAbertas)
)
$emAndamento = @(@($perfilSync, $perfilUpstream, $perfilWatchdog) | Where-Object { $_.emAndamento } | ForEach-Object { $_.nome })
if ($emAndamento.Count -gt 0) {
    $linhasEsteira += ('- Execução em andamento durante a medição: `{0}`' -f ($emAndamento -join '`, `'))
}
if ($script:Degradado) {
    $linhasEsteira += ('- Estado degradado: {0}' -f ($script:Notas -join ' | '))
}

$caminhoReadme = Join-Path $ManagerRoot 'README.md'
if (-not (Test-Path -LiteralPath $caminhoReadme)) {
    throw "README.md ausente em $ManagerRoot"
}
$readmeAtual = [System.IO.File]::ReadAllText($caminhoReadme, $script:Utf8NoBom)
# Normaliza para LF antes de comparar: checkout do Windows pode trazer CRLF e, sem isso,
# o render (LF) pareceria sempre diferente e geraria um commit por execucao.
$eolOriginal = if ($readmeAtual.Contains("`r`n")) { "`r`n" } else { "`n" }
$readmeBase = $readmeAtual -replace "`r`n", "`n"
$novo = Set-BlocoMarcado -Texto $readmeBase -Inicio '<!-- PLACAR:INICIO -->' -Fim '<!-- PLACAR:FIM -->' -Corpo ($linhasPlacar -join "`n")
$novo = Set-BlocoMarcado -Texto $novo -Inicio '<!-- ESTEIRA:INICIO -->' -Fim '<!-- ESTEIRA:FIM -->' -Corpo ($linhasEsteira -join "`n")

$mudouReadme = $novo -ne $readmeBase

if ($mudouJson) {
    $jsonTexto = (($saida | ConvertTo-Json -Depth 10) -replace "`r`n", "`n") + "`n"
    Write-Utf8File -Path $caminhoJson -Content $jsonTexto
    Write-Host "dashboard.json atualizado (hash $hash)"
}
else {
    Write-Host "dashboard.json sem mudanca de conteudo (hash $hash)"
}

if ($mudouReadme) {
    $paraGravar = if ($eolOriginal -eq "`r`n") { $novo -replace "`n", "`r`n" } else { $novo }
    Write-Utf8File -Path $caminhoReadme -Content $paraGravar
    Write-Host 'README.md atualizado'
}
else {
    Write-Host 'README.md sem mudanca de render'
}

$caminhoDocs = Join-Path $ManagerRoot 'docs\index.html'
$mudouHtml = $false
try {
    # Le de volta o dashboard.json para garantir que a pagina reflita exatamente
    # o arquivo publicado (fonte unica), sem recarimbar horario quando nada mudou.
    $fonte = [System.IO.File]::ReadAllText($caminhoJson, $script:Utf8NoBom) | ConvertFrom-Json
    $html = New-DashboardHtml -Dados $fonte
    $htmlAtual = ''
    if (Test-Path -LiteralPath $caminhoDocs) { $htmlAtual = [System.IO.File]::ReadAllText($caminhoDocs, $script:Utf8NoBom) }
    $htmlAtualBase = $htmlAtual -replace "`r`n", "`n"
    if ($html -ne $htmlAtualBase) {
        $eolHtml = if ($htmlAtual.Contains("`r`n")) { "`r`n" } else { "`n" }
        $paraGravar = if ($eolHtml -eq "`r`n") { $html -replace "`n", "`r`n" } else { $html }
        Write-Utf8File -Path $caminhoDocs -Content $paraGravar
        $mudouHtml = $true
        Write-Host 'docs/index.html atualizado'
    }
    else {
        Write-Host 'docs/index.html sem mudanca'
    }
}
catch {
    $script:Degradado = $true
    Add-Nota ("html: {0}" -f $_.Exception.Message)
    Write-Host "::warning title=HTML::docs/index.html nao gerado: $($_.Exception.Message)"
}

$mudou = ($mudouJson -or $mudouReadme -or $mudouHtml)
Write-Host ("== dashboard: estado={0} degradado={1} mudou={2}" -f $estadoGeral, $script:Degradado, $mudou)

if ($env:GITHUB_OUTPUT) {
    "changed=$($mudou.ToString().ToLowerInvariant())" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
    "estado=$estadoGeral" | Out-File -FilePath $env:GITHUB_OUTPUT -Append -Encoding utf8
}

# Nao propaga o codigo de saida de chamadas nativas (gh/git) para o passo seguinte.
$global:LASTEXITCODE = 0
