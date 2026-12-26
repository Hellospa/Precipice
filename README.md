# Precipice

**English** | [简体中文](README.zh-CN.md)

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

Precipice is a self-hosted file sync server for Minecraft modpacks. Admins manage files and versions in a web console, and a Minecraft mod keeps players' clients in sync with the server's current version.

## Features

- **Versions**: each published change creates a new immutable version. The version tree keeps the history, and setting an older version as current is also the rollback path.
- **Buffers**: stage edits, uploads and deletions in a per-version buffer, then publish them together as a new version.
- **Content-addressed storage**: files are stored as SHA-256 blobs, so identical content is shared between versions.
- **Sync modes**: `must` keeps a file in sync, `optional` only fills in missing files, and `ignore` leaves the client's file alone.
- **Web console**: browse files, edit text, drag files in to upload, see version differences, and check server and download stats on the dashboard.
- **Deployment**: separate admin and client credentials, optional HTTPS, Docker Compose, and a Go CLI (`pcli`) for starting and inspecting the server.

## How it works

```text
Minecraft directory ─┐
                     ├─▶ versions ─▶ current version ─▶ Minecraft client
Web console ─────────┘
```

The server scans only the subdirectories listed in `coveredDirs` under `minecraftDir`. Edits and uploads made in the console go into Precipice's version store; they do not write back to `minecraftDir`. Clients use the `/download/*` endpoints to compare local file hashes and fetch what changed. Deletions are applied by the client from that comparison.

## Repository layout

| Path | What it contains |
| --- | --- |
| `pre_server/` | Dart Frog server: API, SQLite index, buffers, download stats and blob storage. `CLI/` holds the Go source for `pcli`. |
| `pre_ui/` | Flutter Web admin console. |
| `share/` | Protocol constants shared by the Dart packages. |
| `docs/` | The Simplified Chinese operations guide. |
| `Dockerfile`, `docker-compose.yml` | Container deployment. |

## Quick start

You need Dart 3.11 or newer, Flutter with Dart 3.11.5 or newer, and the Dart Frog CLI. Docker is optional.

Clone the repository and install the CLI:

```sh
git clone https://github.com/Hellospa/Precipice.git
cd Precipice
dart pub global activate dart_frog_cli
```

1. Set the core options in `pre_server/resources/config.toml`. `minecraftDir` must exist, and `coveredDirs` lists the subdirectories to scan inside it.

   ```toml
   password = "choose-a-strong-password"
   minecraftDir = "/srv/minecraft/versions/1.20.1-forge"
   coveredDirs = ["mods", "config"]
   downloadCode = "generate-a-long-random-string"
   ```

2. Build the web console and copy its output into `pre_server/public/`:

   ```sh
   cd pre_ui
   flutter pub get
   flutter build web --release
   ```

   Copy everything in `pre_ui/build/web/` into `pre_server/public/`.

3. Start the server:

   ```sh
   cd ../pre_server
   dart pub get
   dart_frog dev --port 9000
   ```

   Open <http://localhost:9000> and sign in with `password`. When `minecraftDir` is valid, the first start scans `coveredDirs`, creates the initial version and makes it current.

### Docker

Complete step 2 first so the console files are in `pre_server/public/`. Then, from the repository root:

```sh
cd pre_server
dart pub get
dart_frog build
cd ..
docker compose up -d --build
```

The console is at <http://localhost:9000>. The default Compose file does not mount a Minecraft directory. To scan inside the container, follow the mount example in `docker-compose.yml` and set `minecraftDir` to the path inside the container.

## Minecraft client

The client lives in a separate repository: [precipice-client](https://github.com/Hellospa/precipice-client).

Current build targets are Minecraft 1.20.1 (Forge), 1.21.1 (Fabric) and 1.21.1 (NeoForge). The client connects with the server address and the `downloadCode` from the server config.

## Documentation

- [Operations guide](docs/操作教程.md) (Simplified Chinese): web console walkthrough, configuration, HTTPS, deployment, API reference and troubleshooting.
- [Server notes](pre_server/README.md) (mostly Chinese): HTTPS details and protocol v2 notes for large files and background jobs.
- Wire protocol constants live in [wire.dart](share/lib/wire.dart).

## Development

Run each package's test suite from its own directory:

```sh
cd pre_server && dart test
cd ../pre_ui && flutter test
```

## Contributing

Issues and pull requests are welcome. Keep changes focused and include how you tested them.

## License

Apache License 2.0 (SPDX: `Apache-2.0`). See [LICENSE](LICENSE).
