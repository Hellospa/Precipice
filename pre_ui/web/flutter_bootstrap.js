{{flutter_js}}
{{flutter_build_config}}

// CanvasKit 默认从 gstatic CDN 拉取，国内网络经常连不上，页面启动时会报
// "Failed to fetch dynamically imported module: .../canvaskit.js"。
// 改成同源路径后：flutter run 由 dev server 从 Flutter SDK 里取，
// flutter build web 会把 SDK 的 canvaskit 目录拷进 build/web/canvaskit。
const _serviceWorkerVersion = {{flutter_service_worker_version}};

_flutter.loader.load({
  // 只有发布构建才给出版本号；开发模式下不注册 service worker。
  ...(_serviceWorkerVersion == null
    ? {}
    : {
        serviceWorkerSettings: {
          serviceWorkerVersion: _serviceWorkerVersion,
        },
      }),
  config: {
    canvasKitBaseUrl: 'canvaskit/',
  },
});
