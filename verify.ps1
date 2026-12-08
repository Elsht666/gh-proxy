# 验证 Worker 是否支持分段下载（在你自己的机器上运行）
# 用法：.\verify.ps1 [你的Worker地址]
# 不带参数则默认 workers.dev 地址

param([string]$Worker = "https://gh-proxy-universal.y22558800-2023.workers.dev")

$testUrl = "https://github.com/git/git/archive/refs/heads/master.zip"
$probe = "$Worker/https://github.com/git/git/archive/refs/heads/master.zip"

Write-Host "Worker: $Worker"
Write-Host ""
Write-Host "==> 1) 首页连通性"
try {
    $r = Invoke-WebRequest -Uri "$Worker/" -UseBasicParsing -TimeoutSec 25
    Write-Host "  首页 HTTP $($r.StatusCode) OK"
} catch { Write-Host "  首页失败: $($_.Exception.Message)" }

Write-Host ""
Write-Host "==> 2) Range 分段请求 (bytes=0-1023)"
try {
    $r = Invoke-WebRequest -Uri $probe -Headers @{ Range = "bytes=0-1023" } -UseBasicParsing -TimeoutSec 40
    Write-Host "  HTTP $($r.StatusCode)"
    Write-Host "  Content-Range: $($r.Headers['Content-Range'])"
    Write-Host "  Content-Length: $($r.Headers['Content-Length'])"
    if ($r.StatusCode -eq 206) { Write-Host "  RESULT: 分段生效，可以多线程下载" }
    else { Write-Host "  RESULT: 未返回 206（检查目标直链是否支持 Range）" }
} catch {
    $status = $_.Exception.Response.StatusCode.value__
    Write-Host "  请求失败 HTTP $status : $($_.Exception.Message)"
}

Write-Host ""
Write-Host "==> 3) 第二步分段 (bytes=1000000-1001023)"
try {
    $r = Invoke-WebRequest -Uri $probe -Headers @{ Range = "bytes=1000000-1001023" } -UseBasicParsing -TimeoutSec 40
    Write-Host "  HTTP $($r.StatusCode)  Content-Range: $($r.Headers['Content-Range'])"
} catch {
    Write-Host "  请求失败: $($_.Exception.Message)"
}
