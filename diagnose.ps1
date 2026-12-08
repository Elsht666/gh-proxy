# Network diagnostic for your Worker custom domain - ASCII only for PS 5.1
# Run: .\diagnose.ps1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$target = "elsht.cc.cd"
Write-Host "============================================================"
Write-Host " Diagnose: $target"
Write-Host "============================================================"
Write-Host ""

Write-Host "==> 1) Local DNS resolution"
try {
    $ips = [Net.Dns]::GetHostAddresses($target) | ForEach-Object { $_.IPAddressToString }
    Write-Host "  Resolved: $($ips -join ', ')"
} catch {
    Write-Host "  DNS FAILED: $($_.Exception.Message)"
}

Write-Host ""
Write-Host "==> 2) Proxy environment variables (PowerShell process)"
Write-Host "  http_proxy  = [$env:http_proxy]"
Write-Host "  https_proxy = [$env:https_proxy]"
Write-Host "  HTTP_PROXY  = [$env:HTTP_PROXY]"
Write-Host "  HTTPS_PROXY = [$env:HTTPS_PROXY]"
Write-Host "  (Clash Verge system proxy may apply even if these are empty)"

Write-Host ""
Write-Host "==> 3) TCP connect to CF edge :443 (raw IP)"
$cfIp = "104.21.93.6"
try {
    $c = New-Object Net.Sockets.TcpClient
    $iar = $c.BeginConnect($cfIp, 443, $null, $null)
    $ok = $iar.AsyncWaitHandle.WaitOne(5000)
    if ($ok) {
        Write-Host "  TCP to $cfIp :443 = OK"
        $c.Close()
    } else {
        Write-Host "  TCP to $cfIp :443 = TIMEOUT"
        $c.Close()
    }
} catch {
    Write-Host "  TCP to $cfIp :443 = FAIL: $($_.Exception.Message)"
}

Write-Host ""
Write-Host "==> 4) HTTPS request with SNI ($target)"
try {
    $req = [Net.HttpWebRequest]::Create("https://$target/")
    $req.Method = "GET"
    $req.Timeout = 15000
    $req.ReadWriteTimeout = 15000
    $req.UserAgent = "Mozilla/5.0"
    $resp = $req.GetResponse()
    Write-Host "  HTTP $([int]$resp.StatusCode)  OK"
    $resp.Close()
} catch [Net.WebException] {
    if ($_.Exception.Response) {
        Write-Host "  HTTP $([int]$_.Exception.Response.StatusCode) (server responded)"
    } else {
        Write-Host "  NO RESPONSE: $($_.Exception.Message)"
    }
} catch {
    Write-Host "  FAIL: $($_.Exception.Message)"
}

Write-Host ""
Write-Host "============================================================"
Write-Host " How to read the result"
Write-Host "  - Step 1 DNS fails or shows non-CF IP  -> flush DNS / change resolver"
Write-Host "  - Step 3 TCP TIMEOUT                    -> network blocks CF IP (try proxy OFF/ON)"
Write-Host "  - Step 3 OK but Step 4 NO RESPONSE      -> TLS/SNI blocked, try a browser first"
Write-Host "  - Step 4 HTTP 200                       -> worker reachable, re-run verify.ps1"
Write-Host "============================================================"
