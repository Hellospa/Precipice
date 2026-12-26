# pre_server 的部署镜像。
#
# 构建上下文是仓库根目录（配套的 .dockerignore 已经把本地数据、日志、Flutter 前端排除）：
#   docker build -t pre-server:latest .
# 前置：先在 pre_server/ 里跑 `dart_frog build`，本文件用的是它生成的 pre_server/build。
#
# 与 dart_frog 自动生成的 pre_server/build/Dockerfile 的三点区别：
#   1. `dart compile exe` 不支持 sqlite3 的 build hook（会直接报错），改用 `dart build cli`；
#   2. `FROM scratch` 里既没有 libsqlite3 也没有 shell，排错全靠瞎猜，换成 debian-slim；
#   3. Windows 上生成的 pubspec_overrides.yaml 用反斜杠分隔路径，Linux 的 pub 不认。
FROM dart:stable AS build

WORKDIR /app

COPY pre_server/build/ /app/

# dart_frog build 在 Windows 上写的是 `.dart_frog_path_dependencies\share`；
# Linux 上反斜杠是普通字符，pub 会找不到这个目录。统一成正斜杠。
RUN sed -i 's#\\#/#g' pubspec_overrides.yaml

RUN dart pub get
RUN dart build cli -o /out

FROM debian:bookworm-slim

WORKDIR /app

# bundle 的 bin/ + lib/ 是配套的：native assets（libsqlite3）靠这个相对位置定位。
COPY --from=build /out/bundle/bin/server /app/bin/server
COPY --from=build /out/bundle/lib/ /app/lib/
COPY --from=build /app/public /app/public/
COPY --from=build /app/resources /app/resources

# 服务端只读 PORT：dart_frog 生成的入口不解析命令行参数。
ENV PORT=8080
EXPOSE 8080

CMD ["/app/bin/server"]
