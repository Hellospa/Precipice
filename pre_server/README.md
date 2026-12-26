# pre_server

[![style: dart frog lint][dart_frog_lint_badge]][dart_frog_lint_link]
[![License: MIT][license_badge]][license_link]
[![Powered by Dart Frog](https://img.shields.io/endpoint?url=https://tinyurl.com/dartfrog-badge)](https://dart-frog.dev)

An example application built with dart_frog

## HTTPS

服务端默认只说 HTTP。`resources/config.toml` 里没有 `[https]` 表（或 `enabled = false`）时
行为与以前完全一致，老配置一行都不用改；启用后**同一个端口**改成 HTTPS，
请求处理、鉴权、路由都不受影响。

### 1. 准备证书

自签名证书（内网 / 自己用），Git for Windows、MSYS2 都自带 `openssl`：

```bash
mkdir -p resources/certs
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout resources/certs/server.key \
  -out resources/certs/server.crt \
  -subj "/CN=precipice.local" \
  -addext "subjectAltName=DNS:precipice.local,IP:192.168.1.10"
```

- `CN` / `subjectAltName` 换成客户端实际连接用的域名或 IP。客户端按 SAN 校验，
  `IP:` 写错就会报证书不匹配。
- 私钥是 PKCS#8（`-----BEGIN PRIVATE KEY-----`），OpenSSL 3 默认就是这种格式。

正式证书（Let's Encrypt 等 CA 签发）：`certFile` 放 fullchain——第一段必须是服务器证书，
中间证书跟在后面，顺序不能反；`keyFile` 放对应私钥。

### 2. 配置 `resources/config.toml`

```toml
[https]
enabled = true
certFile = "resources/certs/server.crt" # PEM 证书链
keyFile = "resources/certs/server.key"  # PEM 私钥（PKCS#8）
# keyPassword = "…"                     # 私钥加密时才填
```

路径相对于服务端的工作目录（pcli 启动 backend 时就是 `pre_server/`，和 `minecraftDir` 一样）。
Docker 部署时记得把证书一起挂进镜像。

**证书/私钥不存在、格式不对、密码错都会让服务端启动失败**，不会静默退回 HTTP——
否则你以为已经加密，实际还在明文传输。

### 3. 启动与验证

pcli、`dart_frog dev`、`dart run .dart_frog/server.dart` 都走 `main.dart` 的 `run()`，
改完配置重启即可（改配置不会热重载）：

```text
[INFO] server initialized on port 9000 (https)
[INFO] HTTPS listening on port 9000
```

```bash
curl -k https://127.0.0.1:9000/                     # -k：自签名证书时跳过校验
openssl s_client -connect 127.0.0.1:9000 -brief     # 看协议版本和证书
```

端口沿用原来的 9000（pcli 的 `--backend-port`）。想直接监听 443 需要管理员权限
（Windows 上普通用户不能绑定 443），更常见的做法是交给反向代理，见第 5 节。

pcli 的 `/health`、`/shutdown` 控制通道仍然只监听 `127.0.0.1` 的明文 HTTP：
它是进程间通道，不对外暴露，也不需要证书。

### 4. 客户端

两个客户端都**先试 HTTPS、连不上再退回 HTTP**，服务端开没开 HTTPS 都不用改客户端配置：

- `pre_ui`（Web）：正式构建用**页面自己的 origin** —— 从哪台机器、用 http 还是 https
  打开页面，接口就打回同一台服务器（端口显式带上，IPv6 也处理了）；`flutter run -d chrome`
  调试时页面在 dev server 上，退回 `localhost:9000`。协议仍由连接结果决定，
  登录 / 文件 / 版本三个仓库共用同一份协议缓存。
- `precipice-client`（Java）：`client/net/Wire.java` 的 `send()` 同样先 HTTPS 后 HTTP。

但**自签名证书仍然需要客户端信任**，否则 HTTPS 会握手失败：

- 浏览器：手动信任一次证书（或让服务端用受信任的证书）。
- Java 客户端：`keytool` 导入 truststore，或给 JVM 加 `-Djavax.net.ssl.trustStore=...`。
- 证书 SAN 必须包含客户端实际访问的地址（IP 或域名）。
- 网页本身是 https 时，退回 http 会被浏览器按 mixed content 拦掉 —— 这是浏览器的规则，
  所以对外提供 HTTPS 时证书必须可信，不能指望回退。

### 5. 替代方案：反向代理

如果只想对外提供 443、又不想把私钥交给 Dart 进程，可以让 Caddy / nginx 终止 TLS，
Dart 服务继续监听 `127.0.0.1:9000` 的 HTTP：本项目不用改任何配置。
反向代理还能顺带做 HTTP → HTTPS 301 跳转；本项目本身不做跳转，
用 `http://` 访问 HTTPS 端口会直接握手失败。

## 大文件与后台任务（协议 v2）

- **上传**：`PUT /api/blobs/<sha256>?size=<字节数>`，body 是原始二进制。
  服务端边收边写 `base/.blob_tmp/` 临时文件并增量计算 SHA-256，校验通过后
  rename 到 `base/blob/<hash>.blob`；`HEAD /api/blobs/<sha256>?size=<n>`
  可在上传前检查是否已存在。
- **任务引用**：`FileTaskType.addByHash` / `modifyByHash` 的 appendData 是
  64 位 SHA-256 的 UTF-8 字节。`pre_ui` 会先用原始流上传内容，再提交只含
  路径与哈希的任务；旧客户端仍可继续发送 `add` / `modify` 的旧任务编码。
- **长操作**：`POST /api/advanced` 的 `copy_from`、`POST /api/version` 的
  `copy_to_base` / `push_to_mc_server`、`POST /api/buffer` 的 `publish`
  返回 `202` + `{job}`。`POST /api/jobs` 的 `get` / `list` 查询状态、进度和
  result；任务记录在 `base/indexer/jobs.db`。任务串行执行，期间普通写接口
  返回 `409 job_in_progress`（读接口和下载不受影响）；服务重启会把未完成任务
  标成 failed，不会自动重放。
- **下载**：`POST /download` 不再先压完整包到临时文件，而是按 stored zip
  边读 blob 边写响应，`Content-Length` 预先精确计算；仍是标准 zip。

[dart_frog_lint_badge]: https://img.shields.io/badge/style-dart_frog_lint-1DF9D2.svg
[dart_frog_lint_link]: https://pub.dev/packages/dart_frog_lint
[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
