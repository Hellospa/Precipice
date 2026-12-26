# Precipice

[English](README.md) | **简体中文**

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

Precipice 是一个面向 Minecraft 整合包的自托管文件同步服务。管理员通过 Web 控制台管理文件和版本，玩家客户端的 Minecraft 模组负责与服务器当前版本保持同步。

## 主要功能

- **版本管理**：每次发布都会生成一个不可变的新版本；版本树保留历史，把旧版本设为当前版本即可回滚。
- **缓冲区**：待提交的改动可以先上传到对应版本的缓冲区，确认后再一起发布成新版本。
- **去重存储**：文件按内容的 SHA-256 存为 blob，相同内容在多个版本间共享一份。
- **同步模式**：`must` 要求两端一致，`optional` 只补齐缺失文件，`ignore` 保留客户端原文件不动。
- **Web 控制台**：浏览文件、在线编辑文本、拖拽上传、查看版本差异和服务端与下载统计，界面支持中英文。
- **部署**：管理员密码和客户端下载码分开，可选 HTTPS，支持 Docker Compose，并提供 Go 写的 `pcli` 管理工具。

## 工作原理

```text
Minecraft 目录 ──────┐
                     ├─▶ 版本库 ─▶ 当前版本 ─▶ Minecraft 客户端
Web 控制台编辑/上传 ──┘
```

服务端只扫描 `minecraftDir` 下 `coveredDirs` 列出的子目录。控制台里的编辑和上传会写入 Precipice 自己的版本库，不会改写 `minecraftDir`。客户端通过 `/download/*` 接口提交本地文件哈希、获取差异并下载文件；删除操作也由客户端按对比结果执行。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| `pre_server/` | Dart Frog 服务端：API、SQLite 索引、缓冲区、下载统计和 blob 存储；`CLI/` 里是 `pcli` 的 Go 源码。 |
| `pre_ui/` | Flutter Web 管理控制台。 |
| `share/` | Dart 包共用的协议常量。 |
| `docs/` | 中文操作教程。 |
| `Dockerfile`、`docker-compose.yml` | 容器部署。 |

## 快速开始

需要 Dart 3.11 或更高版本、Flutter（Dart 3.11.5 或更高版本）和 Dart Frog CLI，Docker 可选。

克隆仓库并安装 CLI：

```sh
git clone https://github.com/Hellospa/Precipice.git
cd Precipice
dart pub global activate dart_frog_cli
```

1. 修改 `pre_server/resources/config.toml` 的基本配置。`minecraftDir` 必须是存在的目录，`coveredDirs` 填其中要扫描的子目录。

   ```toml
   password = "设置一个足够强的管理员密码"
   minecraftDir = "/srv/minecraft/versions/1.20.1-forge"
   coveredDirs = ["mods", "config"]
   downloadCode = "设置一个足够长的随机下载码"
   ```

2. 构建 Web 控制台，并把产物复制到 `pre_server/public/`：

   ```sh
   cd pre_ui
   flutter pub get
   flutter build web --release
   ```

   把 `pre_ui/build/web/` 里的全部文件复制到 `pre_server/public/`。

3. 启动服务端：

   ```sh
   cd ../pre_server
   dart pub get
   dart_frog dev --port 9000
   ```

   打开 <http://localhost:9000>，用配置里的 `password` 登录。`minecraftDir` 有效时，首次启动会扫描 `coveredDirs`，生成初始版本并将其设为当前版本。

### Docker

同样先完成第 2 步，让前端文件位于 `pre_server/public/`。然后在仓库根目录执行：

```sh
cd pre_server
dart pub get
dart_frog build
cd ..
docker compose up -d --build
```

控制台地址是 <http://localhost:9000>。默认的 Compose 配置没有挂载 Minecraft 目录；如果要在容器里扫描，可以按 `docker-compose.yml` 里的示例挂载，并把 `minecraftDir` 改成容器内路径。

## Minecraft 客户端

客户端在独立仓库：[precipice-client](https://github.com/Hellospa/precipice-client)。

当前构建目标为 Minecraft 1.20.1（Forge）、1.21.1（Fabric）和 1.21.1（NeoForge）。客户端使用服务地址和服务端配置里的 `downloadCode` 连接。

## 文档

- [操作教程](docs/操作教程.md)：控制台用法、部署、HTTPS、API 速查和故障排查。
- [服务端说明](pre_server/README.md)：HTTPS 配置，以及大文件和后台任务（协议 v2）的记录。
- 通信协议常量在 [wire.dart](share/lib/wire.dart)。

## 开发

两个包的测试都在各自目录下运行：

```sh
cd pre_server && dart test
cd ../pre_ui && flutter test
```

## 参与贡献

欢迎提交 Issue 和 Pull Request。改动尽量聚焦，并在说明里写清验证方式。

## 许可证

项目采用 [Apache License 2.0](LICENSE) 许可证（SPDX：`Apache-2.0`）。
