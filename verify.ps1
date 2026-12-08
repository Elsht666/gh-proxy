# Verify Range support of the built Worker (run on your own machine)
# Usage: .\verify.ps1 [-TestUrl "original-direct-url"] [-Worker "https://elsht.cc.cd"]
# If TestUrl is omitted, a standard GitHub zip is used for the probe.

param(
    [string]$Worker = "https://elsht.cc.cd",
    [string]$TestUrl = "https://github.com/git/git/archive/refs/heads/master.zip"
)

$probe = "$Worker/$TestUrl"

Write-Host "Worker : $Worker"
Write-Host "Target : $TestUrl"
Write-Host ""

Write-Host "==> 1) Homepage"
try {
    $r = Invoke-WebRequest -Uri "$Worker/" -UseBasicParsing -TimeoutSec 25
    Write-Host "  HTTP $($r.StatusCode) OK"
} catch { Write-Host "  FAILED: $($_.Exception.Message)" }

Write-Host ""
Write-Host "==> 2) Range request bytes=0-1023"
try {
    $r = Invoke-WebRequest -Uri $probe -Headers @{ Range = "bytes=0-1023" } -UseBasicParsing -TimeoutSec 40
    Write-Host "  HTTP $($r.StatusCode)"
    Write-Host "  Content-Range: $($r.Headers['Content-Range'])"
    Write-Host "  Content-Length: $($r.Headers['Content-Length'])"
    if ($r.StatusCode -eq 206) { Write-Host "  RESULT: RANGE OK - multi-thread download will work" }
    else { Write-Host "  RESULT: NOT 206 - target may not support Range" }
} catch {
    $status = $_.Exception.Response.StatusCode.value__
    Write-Host "  FAILED HTTP $status : $($_.Exception.Message)"
}

Write-Host ""
Write-Host "==> 3) Second range bytes=1000000-1001023"
try {
    $r = Invoke-WebRequest -Uri $probe -Headers @{ Range = "bytes=1000000-1001023" } -UseBasicParsing -TimeoutSec 40
    Write-Host "  HTTP $($r.StatusCode)  Content-Range: $($r.Headers['Content-Range'])"
} catch {
    Write-Host "  FAILED: $($_.Exception.Message)"
}
