'use strict'

/**
 * gh-proxy 通用反代版 (基于 hunshcn/gh-proxy, MIT)
 * - 任意 http(s) 直链代理，不再限制 GitHub 域名
 * - 完整透传 Range / Content-Range / Accept-Ranges，支持多线程分段下载
 * - SSRF 防护：拒绝内网 IP 字面量 / localhost / 云元数据地址
 * - 可选访问口令：设置 ACCESS_KEY 后需在 URL 带 ?key=xxx
 */

// ===== 配置 =====
// 路由前缀。若把 Worker 绑在 gh.你的域名/proxy/* 路由，改成 '/proxy/'
const PREFIX = '/'
// 可选访问口令：用 `wrangler secret put ACCESS_KEY` 设置；留空则任何人可用
const ACCESS_KEY = globalThis.ACCESS_KEY || ''

const PREFLIGHT_INIT = {
    status: 204,
    headers: new Headers({
        'access-control-allow-origin': '*',
        'access-control-allow-methods': 'GET,POST,PUT,PATCH,DELETE,HEAD,OPTIONS',
        'access-control-allow-headers': '*',
        'access-control-max-age': '1728000',
    }),
}

/** 拒绝代理到内网 / 本地 / 元数据地址，避免被当作 SSRF 跳板 */
function isBlockedHost(hostname) {
    const h = String(hostname || '').toLowerCase().replace(/^\[|\]$/g, '')
    if (!h) return true
    if (h === 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) return true
    if (h === '0.0.0.0' || h === '::' || h === '::1') return true
    const ipv4 = h.match(/^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/)
    if (ipv4) {
        const a = +ipv4[1], b = +ipv4[2]
        if (a === 0 || a === 10 || a === 127) return true
        if (a === 169 && b === 254) return true                 // link-local + 169.254.169.254 元数据
        if (a === 172 && b >= 16 && b <= 31) return true        // 内网
        if (a === 192 && b === 168) return true
        if (a === 100 && b >= 64 && b <= 127) return true       // CGNAT
        return false
    }
    if (/^f[cd][0-9a-f]{2}:/.test(h)) return true               // IPv6 ULA
    if (/^fe[89ab][0-9a-f]:/.test(h)) return true               // IPv6 link-local
    return false
}

function makeRes(body, status = 200, headers = {}) {
    headers['access-control-allow-origin'] = '*'
    return new Response(body, { status, headers })
}

function newUrl(urlStr) {
    try {
        return new URL(urlStr)
    } catch (err) {
        return null
    }
}

addEventListener('fetch', e => {
    e.respondWith(
        fetchHandler(e).catch(err =>
            makeRes('proxy error:\n' + (err && err.stack ? err.stack : err), 502)
        )
    )
})

async function fetchHandler(e) {
    const req = e.request
    const urlObj = new URL(req.url)

    // 可选口令：从 URL 里取出并剥离，避免它混进目标地址
    const key = urlObj.searchParams.get('key')
    urlObj.searchParams.delete('key')
    if (ACCESS_KEY && key !== ACCESS_KEY) {
        return makeRes('unauthorized: add ?key=YOUR_KEY', 401)
    }

    // 去掉 origin + 前缀，还原成目标 URL（Workers 会把 // 合并，这里还原）
    let path = urlObj.href.slice(urlObj.origin.length + PREFIX.length)
        .replace(/^https?:\/+/, 'https://')

    // 根路径返回内嵌说明页
    if (!path || path === '/') {
        return makeRes(HOME_PAGE, 200, { 'content-type': 'text/html; charset=utf-8' })
    }

    // CORS 预检
    if (req.method === 'OPTIONS' && req.headers.has('access-control-request-headers')) {
        return new Response(null, PREFLIGHT_INIT)
    }

    let urlStr = path
    if (!/^https?:\/\//i.test(urlStr)) urlStr = 'https://' + urlStr
    const target = newUrl(urlStr)
    if (!target) return makeRes('invalid url', 400)
    if (target.protocol !== 'http:' && target.protocol !== 'https:') return makeRes('blocked protocol', 400)
    if (isBlockedHost(target.hostname)) return makeRes('blocked host (private address)', 403)

    return proxy(req, target)
}

async function proxy(req, target, depth = 0) {
    const reqHdrNew = new Headers(req.headers)
    // 去掉 Cloudflare 注入的头和 hop-by-hop 头，避免回传给源站
    ;['cf-connecting-ip', 'cf-ipcountry', 'cf-ray', 'cf-visitor', 'cf-request-id',
      'host', 'connection', 'proxy-connection', 'x-forwarded-for'].forEach(h => reqHdrNew.delete(h))

    const reqInit = {
        method: req.method,
        headers: reqHdrNew,
        redirect: 'manual',
        body: req.body,
    }

    let res
    try {
        res = await fetch(target.href, reqInit)
    } catch (err) {
        return makeRes('upstream fetch failed: ' + err.message, 502)
    }

    const resHdrNew = new Headers(res.headers)
    const status = res.status

    // 重定向：把 Location 重写成走代理的地址，让客户端重新发起（Range 头由客户端带上）
    if (status >= 300 && status < 400 && resHdrNew.has('location')) {
        if (depth >= 5) return makeRes('too many redirects', 502)
        const next = newUrl(new URL(resHdrNew.get('location'), target.href).href)
        if (!next) return makeRes('bad redirect', 502)
        if (isBlockedHost(next.hostname)) return makeRes('blocked redirect host', 403)
        resHdrNew.set('location', PREFIX + next.href)
        return new Response(res.body, { status, headers: resHdrNew })
    }

    // 暴露所有响应头给浏览器（网页端 fetch 多线程需要读到 Content-Length / Content-Range）
    resHdrNew.set('access-control-allow-origin', '*')
    resHdrNew.set('access-control-expose-headers', '*')
    resHdrNew.delete('content-security-policy')
    resHdrNew.delete('content-security-policy-report-only')
    resHdrNew.delete('clear-site-data')

    // 注意：Content-Range / Accept-Ranges / Content-Length / 206 状态全部原样透传，
    // 这是 aria2 / 浏览器多线程分段下载能生效的关键，不要改动这段逻辑。
    return new Response(res.body, { status, headers: resHdrNew })
}

const HOME_PAGE = `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>GH Proxy · 通用反代</title>
<style>
body{font-family:system-ui,-apple-system,"Segoe UI",sans-serif;max-width:720px;margin:60px auto;padding:0 20px;line-height:1.7;color:#222}
h1{font-size:24px}code{background:#f2f3f5;padding:2px 6px;border-radius:4px;font-size:13px}
pre{background:#f6f7f9;padding:14px;border-radius:8px;overflow:auto;font-size:13px}
a{color:#2563eb}small{color:#666}
</style></head><body>
<h1>GH Proxy · 通用反代</h1>
<p>把任意直链原样拼在本域名后面即可代理下载，支持 HTTP Range 分段（多线程 / 断点续传）。</p>
<h3>用法</h3>
<pre>https://你的域名/https://example.com/bigfile.zip
https://你的域名/example.com/bigfile.zip   (省略协议也可)</pre>
<h3>分段下载示例</h3>
<pre>curl -r 0-1023 -I "https://你的域名/https://example.com/bigfile.zip"
# 返回 206 Partial Content 即表示支持分段</pre>
<p><small>基于 <a href="https://github.com/hunshcn/gh-proxy" target="_blank" rel="noopener">hunshcn/gh-proxy</a> (MIT) 改造。仅供自用，请不要开放给不受信任的人，以免被滥用。</small></p>
</body></html>`
