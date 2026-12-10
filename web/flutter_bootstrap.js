{{flutter_js}}
{{flutter_build_config}}

// Modo sin conexión con el service worker propio (web/sw.js), no con el de
// Flutter, que está obsoleto. Su versión es el hash de main.dart.js, así
// que cambia con cada build; sin hash (build local sin
// --web-content-hash) no se usa para no servir versiones viejas.
(function () {
  var build = (_flutter.buildConfig.builds || []).filter(function (b) {
    return b && b.mainJsPath;
  })[0];
  var hash = /^main\.dart\.([0-9a-f]{8})\.js$/.exec((build && build.mainJsPath) || '');
  if (!window.gymPwa) return;
  if (hash) {
    window.gymPwa.register(hash[1]);
  } else {
    window.gymPwa.unregister();
  }
})();

_flutter.loader.load();
