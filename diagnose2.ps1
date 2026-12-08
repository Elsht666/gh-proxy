# Pinpoint HTTPS failure: system proxy vs direct, new domain vs known-good domain
# ASCII only for Windows PowerShell 5.1. Run: .\diagnose2.ps1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Test-Https($url, $useProxy) {
    $req = [Net.HttpWebRequest]::Create($url)
    $req.Method = "GET"
    $req.Timeout = 15000
    $req.ReadWriteTimeout = 15000
    $req.UserAgent = "Mozilla/5.0"
    if (-not $useProxy) { $req.Proxy = $null }
    try {
        $resp = $req.GetResponse()
        $code = [int]$resp.StatusCode
        $resp.Close()
        return "HTTP $code"
    } catch [Net.WebException] {
        if ($_.Exception.Response) { return "HTTP $([int]$_.Exception.Response.StatusCode)" }
        return "FAIL: $($_.Exception.Message)"
    } catch {
        return "FAIL: $($_.Exception.Message)"
    }
}

Write-Host "=== WinINET system proxy setting (read from registry) ==="
try {
    $reg = Get-ItemProperty "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings"
    Write-Host "  ProxyEnable = $($reg.ProxyEnable)"
    Write-Host "  ProxyServer = [$($reg.ProxyServer)]"
} catch { Write-Host "  registry read failed" }
Write-Host ""

Write-Host "=== Test matrix ==="
Write-Host ""
Write-Host "-- elsht.cc.cd (new domain) --"
Write-Host "  direct (no proxy)  : $(Test-Https 'https://elsht.cc.cd/' $false)"
Write-Host "  system proxy       : $(Test-Https 'https://elsht.cc.cd/' $true)"
Write-Host ""
Write-Host "-- dnld.de5.net (known working, control group) --"
Write-Host "  direct (no proxy)  : $(Test-Https 'https://dnld.de5.net/' $false)"
Write-Host "  system proxy       : $(Test-Https 'https://dnld.de5.net/' $true)"
Write-Host ""

Write-Host "=== How to read ==="
Write-Host "  elsht direct OK + dnld anything  -> new domain fine, verify.ps1 proxy issue; use download.ps1"
Write-Host "  all four FAIL                     -> .NET TLS stack issue; use browser or curl instead"
Write-Host "  elsht FAIL but dnld OK (both)     -> elsht.cc.cd specifically blocked; try another domain"
Write-Host "  direct OK but proxy FAIL          -> turn OFF system proxy (Clash Verge)"
