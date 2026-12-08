# One-click local deploy to Cloudflare Workers (Windows PowerShell)
# Usage: copy .env.local.example to .env.local, fill tokens, then run: .\deploy-local.ps1

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$envFile = Join-Path $root '.env.local'
if (-not (Test-Path $envFile)) {
    Write-Error "Missing .env.local. Copy .env.local.example to .env.local and fill the tokens."
    exit 1
}

Get-Content $envFile | ForEach-Object {
    $line = $_.Trim()
    if ($line -and -not $line.StartsWith('#') -and $line -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        [Environment]::SetEnvironmentVariable($matches[1], $matches[2], 'Process')
    }
}
if (-not $env:CLOUDFLARE_API_TOKEN -or -not $env:CLOUDFLARE_ACCOUNT_ID) {
    Write-Error "Tokens incomplete. Check .env.local."
    exit 1
}

Write-Host "==> Deploying with npx wrangler..."
npx --yes wrangler@latest deploy

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "==> Deploy done. Bind custom domain at: Workers -> your Worker -> Settings -> Triggers -> Custom Domains"
}
