# Verify Range support of the built Worker (run on your own machine)
# Windows PowerShell 5.1 compatible: forces TLS 1.2 and uses HttpWebRequest.AddRange,
# because Invoke-WebRequest cannot set the restricted "Range" header in PS 5.1.
# Usage: .\verify.ps1 [-TestUrl "original-direct-url"] [-Worker "https://gh.dnld.de5.net"]

param(
    [string]$Worker = "https://gh.dnld.de5.net",
    [string]$TestUrl = "https://github.com/git/git/archive/refs/heads/master.zip"
)

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$probe = "$Worker/$TestUrl"

Write-Host "Worker : $Worker"
Write-Host "Target : $TestUrl"
Write-Host ""

function Get-Status($url) {
    try {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.Method = "GET"
        $req.Timeout = 20000
        $req.ReadWriteTimeout = 20000
        $req.UserAgent = "Mozilla/5.0"
        $resp = $req.GetResponse()
        $code = [int]$resp.StatusCode
        $resp.Close()
        return $code
    } catch [Net.WebException] {
        if ($_.Exception.Response) {
            return [int]$_.Exception.Response.StatusCode
        }
        return 0
    } catch {
        Write-Host "  ERR: $($_.Exception.Message)"
        return 0
    }
}

function Probe-Range($url, $start, $end) {
    try {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.Method = "GET"
        $req.AddRange($start, $end)
        $req.Timeout = 40000
        $req.ReadWriteTimeout = 40000
        $req.UserAgent = "Mozilla/5.0"
        $resp = $req.GetResponse()
        $code = [int]$resp.StatusCode
        $cr = $resp.Headers["Content-Range"]
        $cl = $resp.Headers["Content-Length"]
        $resp.Close()
        return @{ Status=$code; CR=$cr; CL=$cl }
    } catch [Net.WebException] {
        if ($_.Exception.Response) {
            $r = $_.Exception.Response
            $code = [int]$r.StatusCode
            $cr = $r.Headers["Content-Range"]
            $r.Close()
            return @{ Status=$code; CR=$cr; CL="" }
        }
        return @{ Status=0; CR=""; CL="ERR $($_.Exception.Message)" }
    } catch {
        return @{ Status=0; CR=""; CL="ERR $($_.Exception.Message)" }
    }
}

Write-Host "==> 1) Homepage"
$code = Get-Status "$Worker/"
if ($code -gt 0) {
    Write-Host "  HTTP $code"
} else {
    Write-Host "  FAILED - worker unreachable (check network / DNS)"
}

Write-Host ""
Write-Host "==> 2) Range request bytes=0-1023"
$r = Probe-Range $probe 0 1023
Write-Host "  HTTP $($r.Status)"
Write-Host "  Content-Range: $($r.CR)"
Write-Host "  Content-Length: $($r.CL)"
if ($r.Status -eq 206) {
    Write-Host "  RESULT: RANGE OK - multi-thread download will work"
} else {
    Write-Host "  RESULT: NOT 206 - target may not support Range"
}

Write-Host ""
Write-Host "==> 3) Second range bytes=1000000-1001023"
$r2 = Probe-Range $probe 1000000 1001023
Write-Host "  HTTP $($r2.Status)  Content-Range: $($r2.CR)"
