param(
    [string]$CloudApiUrl = "https://voxguild-api.onrender.com",
    [string]$CloudVoiceWssUrl = "wss://voxguild-voice.onrender.com/ws/voice",
    [string]$Version = "0.8.3",
    [int]$BuildNumber = 12
)

$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$GhExe = "C:\Program Files\GitHub CLI\gh.exe"

Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host "  VOXGUILD - PUBLICAR NA NUVEM 24/7 (NEON + RENDER + NETLIFY)    " -ForegroundColor Cyan
Write-Host "=================================================================" -ForegroundColor Cyan
Write-Host ""

if (-not (Test-Path $GhExe)) {
    throw "GitHub CLI (gh.exe) nao encontrado em '$GhExe'."
}

# 1. Authenticate GitHub CLI if needed
$logged = $false
try {
    & $GhExe auth status 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $logged = $true }
} catch {}

if (-not $logged) {
    Write-Host "[Passo 1/4] Conectando sua conta do GitHub no navegador..." -ForegroundColor Yellow
    & $GhExe auth login --hostname github.com --git-protocol https --web
    if ($LASTEXITCODE -ne 0) { throw "Login no GitHub cancelado." }
}
Write-Host "[OK] Conta GitHub conectada!" -ForegroundColor Green

# 2. Ask/confirm Render URLs (user can customize if Render adds a suffix like voxguild-api-xxxx.onrender.com)
Write-Host ""
$inputApi = Read-Host "URL do servidor Elixir no Render (ENTER para usar $CloudApiUrl)"
if ($inputApi -and $inputApi.Trim() -ne "") {
    $CloudApiUrl = $inputApi.Trim().TrimEnd("/")
}
$inputVoice = Read-Host "URL WebSocket do servidor Go no Render (ENTER para usar $CloudVoiceWssUrl)"
if ($inputVoice -and $inputVoice.Trim() -ne "") {
    $CloudVoiceWssUrl = $inputVoice.Trim()
}

# Update render.yaml & netlify-site/index.html with chosen URLs
$ApiHostOrigin = $CloudApiUrl
$VoiceHttpsOrigin = ($CloudVoiceWssUrl -replace "^wss://", "https://" -replace "^ws://", "http://" -replace "/ws/voice$", "")

$renderYamlPath = Join-Path $Root "render.yaml"
$ry = [System.IO.File]::ReadAllText($renderYamlPath, [System.Text.UTF8Encoding]::new($false))
$ry = [regex]::Replace($ry, "wss://[^\s]+/ws/voice", $CloudVoiceWssUrl)
$ry = [regex]::Replace($ry, "https://[^\s]+/internal/voice/events", "$ApiHostOrigin/internal/voice/events")
$ry = [regex]::Replace($ry, "(VOICE_SFU_INTERNAL_URL\s+value:\s+)https://[^\s]+", "`${1}$VoiceHttpsOrigin")
[System.IO.File]::WriteAllText($renderYamlPath, $ry, [System.Text.UTF8Encoding]::new($false))

$netlifyHtmlPath = Join-Path $Root "netlify-site\index.html"
if (Test-Path $netlifyHtmlPath) {
    $nh = [System.IO.File]::ReadAllText($netlifyHtmlPath, [System.Text.UTF8Encoding]::new($false))
    $nh = [regex]::Replace($nh, 'value="https://[^"]+"', "value=`"$CloudApiUrl`"")
    [System.IO.File]::WriteAllText($netlifyHtmlPath, $nh, [System.Text.UTF8Encoding]::new($false))
}

# 3. Ensure Git repo + GitHub remote exist
Set-Location $Root
$hasRemote = $false
try {
    $rem = git remote get-url origin 2>$null
    if ($LASTEXITCODE -eq 0 -and $rem) { $hasRemote = $true }
} catch {}

if (-not $hasRemote) {
    Write-Host "[Passo 2/4] Criando repositorio 'voxguild' na sua conta do GitHub..." -ForegroundColor Cyan
    & $GhExe repo create voxguild --public --source=. --remote=origin
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Aviso: se o repositorio 'voxguild' ja existir no seu GitHub, vinculando automaticamente..." -ForegroundColor Yellow
        $ghUser = (& $GhExe api user --jq ".login").Trim()
        git remote add origin "https://github.com/$ghUser/voxguild.git"
    }
}

$RepoSlug = (& $GhExe repo view --json nameWithOwner --jq ".nameWithOwner").Trim()
Write-Host "[OK] Repositorio GitHub: https://github.com/$RepoSlug" -ForegroundColor Green

# 4. Package Windows .zip pre-configured to $CloudApiUrl and upload to GitHub Releases!
Write-Host "[Passo 3/4] Empacotando VoxGuild v$Version ja apontado para a Nuvem ($CloudApiUrl)..." -ForegroundColor Cyan
& (Join-Path $Root "publish-release.ps1") -Version $Version -BuildNumber $BuildNumber -ServerUrl $CloudApiUrl

$ZipPath = Join-Path $Root "backend-elixir\priv\uploads\releases\VoxGuild-Windows-v$Version.zip"
$Tag = "v$Version"
$PermanentDownloadUrl = "https://github.com/$RepoSlug/releases/download/$Tag/VoxGuild-Windows-v$Version.zip"

Write-Host "-> Enviando instalador Windows (.zip) para o GitHub Releases CDN ($Tag)..." -ForegroundColor Cyan
$relExists = $false
try {
    & $GhExe release view $Tag 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0) { $relExists = $true }
} catch {}

if ($relExists) {
    & $GhExe release upload $Tag $ZipPath --clobber
} else {
    & $GhExe release create $Tag $ZipPath --title "VoxGuild Windows Desktop v$Version" --notes "Instalador Windows pre-configurado para o servidor na nuvem ($CloudApiUrl) com Auto-Updater integrado."
}

# Bake permanent GitHub Releases CDN downloadUrl into latest.json so Render Free never loses the download!
$ManifestPath = Join-Path $Root "backend-elixir\priv\uploads\releases\latest.json"
$manifestObj = Get-Content $ManifestPath -Raw | ConvertFrom-Json
$manifestObj | Add-Member -NotePropertyName "downloadUrl" -NotePropertyValue $PermanentDownloadUrl -Force
$manifestJson = $manifestObj | ConvertTo-Json -Depth 4
[System.IO.File]::WriteAllText($ManifestPath, $manifestJson, [System.Text.UTF8Encoding]::new($false))

# Also update local VoxGuild-Desktop\server_config.json so the user's own app connects to the Cloud!
$DeskDir = Join-Path $Root "VoxGuild-Desktop"
if (Test-Path $DeskDir) {
    $cfgJson = @{ apiBaseUrl = $CloudApiUrl } | ConvertTo-Json
    [System.IO.File]::WriteAllText((Join-Path $DeskDir "server_config.json"), $cfgJson, [System.Text.UTF8Encoding]::new($false))
}

# 5. Commit & push everything to GitHub
Write-Host "[Passo 4/4] Enviando codigo + manifesto de atualizacao para o GitHub..." -ForegroundColor Cyan
git add -A
git commit -m "chore(cloud): configure Render + Neon + Netlify release v$Version" 2>$null
git push -u origin main --force

Write-Host ""
Write-Host "=================================================================" -ForegroundColor Green
Write-Host "  REPOSITORIO E INSTALADOR PUBLICADOS NO GITHUB COM SUCESSO!     " -ForegroundColor Green
Write-Host "=================================================================" -ForegroundColor Green
Write-Host ""
Write-Host "Agora finalize os 2 cliques no navegador (vou abrir as abas para voce):" -ForegroundColor Yellow
Write-Host "  1. No NEON.TECH: copie sua Connection String (postgresql://...neon.tech/...?sslmode=require)"
Write-Host "  2. No RENDER.COM (New Blueprint): escolha o repo '$RepoSlug', cole o DATABASE_URL do Neon e clique em Deploy!"
Write-Host "     (Dica: para Voz no Render Free, crie uma chave TURN gratis em https://www.metered.ca/tools/openrelay/ e cole TURN_URLS, TURN_USERNAME e TURN_CREDENTIAL)"
Write-Host "  3. No NETLIFY (app.netlify.com/drop): arraste a pasta 'netlify-site' que abri na sua tela!"
Write-Host "     -> O link que o Netlify gerar (ex: https://voxguild.netlify.app) OU $CloudApiUrl/download"
Write-Host "        e o link definitivo 24/7 para mandar para todos os seus amigos (mesmo com seu PC desligado)!"
Write-Host "=================================================================" -ForegroundColor Cyan

Start-Process "https://console.neon.tech/app/org-icy-field-64546576/projects"
Start-Process "https://dashboard.render.com/blueprints"
Start-Process "https://app.netlify.com/drop"
Start-Process "explorer.exe" -ArgumentList "`"$(Join-Path $Root 'netlify-site')`""
