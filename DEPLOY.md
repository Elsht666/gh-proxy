# gh-proxy 通用反代版 · 自建部署说明

基于 `hunshcn/gh-proxy`（MIT License）改造：去掉 GitHub 域名限制，任意直链都能代理，完整透传 Range 分段，可配合 aria2 多线程 / 断点续传下载大文件。

## 当前部署状态（2026-12-08）

- **Worker 已上线**：`https://gh-proxy-universal.y22558800-2023.workers.dev`
- **GitHub fork 已建**：`https://github.com/Elsht666/gh-proxy`（main 分支已推送改造代码，不含 workflow）
- **Actions Secrets 已配置**：`CLOUDFLARE_API_TOKEN`、`CLOUDFLARE_ACCOUNT_ID` 已用 sealed box 加密写入
- **待完成 1**：GitHub 令牌补 `workflow` scope 后推送 `.github/workflows/deploy.yml`（已暂存，一条命令即可）
- **待完成 2**：在 Cloudflare 控制台给 Worker 绑定自有域名
- **待完成 3**：在你本机运行 `.\verify.ps1` 确认目标直链返回 206
- **安全**：三个令牌曾明文出现在对话中，完成后请立刻在 CF 与 GitHub 后台 revoke；`.env.local` 已被 git 忽略，不会入库

## 一、这个 Worker 做什么

- 把任意 `http(s)` 直链原样拼在你的域名后面，由 Cloudflare 边缘节点转发
- 透传 `Range` / `Content-Range` / `206`，多线程分段和断点续传都能用
- 内置 SSRF 防护：拒绝代理内网 / localhost / 云元数据地址
- 可选访问口令（`ACCESS_KEY`），避免公开被滥用
- 纯流式转发，**不存盘**，所以不需要 R2 / KV / 数据库

## 二、需要你提供的东西（一次性）

| 项目 | 用途 | 是否必须 |
|---|---|---|
| Cloudflare Account ID | 指定部署到哪个账号 | 必须 |
| Cloudflare API Token | 允许脚本/Actions 部署 Worker | 必须 |
| 一个托管在 Cloudflare 的域名 | 绑定自定义访问域名 | 必须（也可用免费 workers.dev） |
| GitHub 账号 | 托管 fork、跑自动部署 | 可选（只用本地脚本则不需要） |

### 获取 Cloudflare Account ID
1. 登录 https://dash.cloudflare.com
2. 右侧栏或任意域名概览页 → 复制「Account ID」（32 位十六进制）

### 获取 Cloudflare API Token（最小权限）
1. https://dash.cloudflare.com/profile/api-tokens → **Create Token**
2. 用模板 **Edit Cloudflare Workers**，或自定义：
   - Account → `Workers Scripts` → **Edit**
   - （若要脚本自动绑域名再加）Zone → `DNS` → **Edit**
3. Create Token 后**立刻复制保存**（只显示一次）

> 安全建议：单独建一个只含 Workers 权限的令牌，不要用 Global API Key。

## 三、两种部署方式（都配好了，任选其一或都用）

### 方式 A：本地一键部署（最快，先用这个验证）
1. 把 `.env.local.example` 复制为 `.env.local`
2. 填入 `CLOUDFLARE_API_TOKEN` 和 `CLOUDFLARE_ACCOUNT_ID`
3. PowerShell 里进入目录，运行：
   ```powershell
   cd C:\GithubStock\gh-proxy
   .\deploy-local.ps1
   ```
4. 成功后会给出 `https://gh-proxy-universal.<你的账号>.workers.dev`

### 方式 B：GitHub Actions 自动部署（改代码 push 即自动更新）
1. 在 GitHub 上 Fork 本仓库到你的账号
2. 仓库 → Settings → Secrets and variables → Actions → New repository secret，添加两条：
   - `CLOUDFLARE_API_TOKEN` = 你的令牌
   - `CLOUDFLARE_ACCOUNT_ID` = 你的 Account ID
3. 以后 push 到 `main` 分支就会自动部署；也可在 Actions 页手动触发

## 四、绑定自己的域名

在 Cloudflare 控制台 → Workers & Pages → `gh-proxy-universal` → Settings → Triggers → Custom Domains → Add Custom Domain，填 `gh.你的域名` 即可（需该域名 NS 已在 Cloudflare）。

## 五、可选：设置访问口令

防止通道被陌生人滥用：
```powershell
npx --yes wrangler@latest secret put ACCESS_KEY
# 输入一个随机字符串
```
设置后，下载链接要带 `?key=你设的口令`，例如：
```
https://gh.你的域名/https://example.com/big.zip?key=yourkey
```
不设置则任何人都可用。

## 六、验证分段下载是否生效

```powershell
curl -r 0-1023 -I "https://gh.你的域名/https://example.com/big.zip"
```
看到 `HTTP/2 206` 和 `Content-Range: bytes 0-1023/...` 就说明多线程分段可用。

## 七、aria2 多线程下载通用命令（换成你有权下载的文件）

```powershell
aria2c -x 16 -s 16 -k 4M --file-allocation=none `
  --continue=true --max-tries=5 --retry-wait=3 `
  --summary-interval=5 -o "文件名.zip" `
  "https://gh.你的域名/https://example.com/你的文件直链"
```

- `-x 16 -s 16`：16 连接并发（卡就降到 8）
- `--continue=true`：中断后重跑同一命令自动续传
- 目标磁盘必须 NTFS，剩余空间留够

## 八、限制与提醒

- 这是**通用工具**，不针对任何特定文件；请只用于你有权下载的内容
- 免费 Workers 每天 10 万次请求 / 每分钟 1000 次，个人下载足够
- 极长时间挂 16 连接可能被边缘节点限流，断了重跑即可续传
- 开放代理有被滥用风险，建议设置 `ACCESS_KEY`
