# Interactive downloader via your own worker - no manual URL editing.
# Run:  .\download.ps1
# It asks for the direct link and output name, then calls aria2c.
# Windows PowerShell 5.1 compatible (ASCII only).

$Worker = "https://gh.dnld.de5.net"

Write-Host "============================================================"
Write-Host " Multi-thread downloader via $Worker"
Write-Host "============================================================"
Write-Host ""

# Locate aria2c
$aria = Get-Command aria2c -ErrorAction SilentlyContinue
if (-not $aria) {
    Write-Host "[ERROR] aria2c not found in PATH. Install with: winget install aria2.aria2"
    exit 1
}
Write-Host "[OK] aria2c found: $($aria.Source)"
Write-Host ""

# Ask for the direct link
$direct = Read-Host "Paste the DIRECT file URL (e.g. https://example.com/file.zip)"
$direct = $direct.Trim()
if (-not $direct) {
    Write-Host "[ERROR] No URL entered."
    exit 1
}
if ($direct -notmatch '^https?://') {
    Write-Host "[ERROR] URL must start with http:// or https://"
    exit 1
}

# Ask for output name
$name = Read-Host "Output file name (press Enter for 'download.bin')"
$name = $name.Trim()
if (-not $name) { $name = "download.bin" }
if ($name -match '[\\/:*?"<>|]') {
    Write-Host "[ERROR] File name contains invalid characters."
    exit 1
}

# Build worker URL
$workerUrl = "$Worker/$direct"

Write-Host ""
Write-Host "------------------------------------------------------------"
Write-Host "Worker URL : $workerUrl"
Write-Host "Save as    : $name"
Write-Host "------------------------------------------------------------"
Write-Host ""
Write-Host "Starting aria2c with 16 connections (Ctrl+C to pause; re-run to resume)..."
Write-Host ""

# Run aria2c: 16 connections, resume, retry, no pre-allocation
& aria2c -x 16 -s 16 -k 4M --file-allocation=none `
    --continue=true --max-tries=5 --retry-wait=3 `
    --summary-interval=5 -o $name $workerUrl

Write-Host ""
Write-Host "Done. If interrupted, run this script again with the same URL and name to resume."
