import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'offline_state.dart';

export 'offline_state.dart';

class PwaService {
  PwaService._();

  static OfflineState get offlineState {
    if (!(web.window.navigator as JSObject).has('serviceWorker')) {
      return OfflineState.unsupported;
    }
    // web/sw.js solo toma el control cuando ha terminado de guardar la app.
    return web.window.navigator.serviceWorker.controller != null
        ? OfflineState.ready
        : OfflineState.preparing;
  }

  /// Screen Wake Lock: Safari 16.4+; en la app de la pantalla de inicio de
  /// iOS, desde iOS 18.4.
  static bool get canKeepScreenOn =>
      (web.window.navigator as JSObject).has('wakeLock');

  static bool _wanted = false;
  static bool _requesting = false;
  static web.WakeLockSentinel? _sentinel;
  static JSFunction? _onVisibility;

  /// Pide (o suelta) que la pantalla no se apague. El navegador lo suelta
  /// solo al pasar a segundo plano; al volver se pide otra vez.
  static void keepScreenOn(bool on) {
    _wanted = on;
    if (on) {
      _onVisibility ??= _listenVisibility();
      _acquire();
    } else {
      final sentinel = _sentinel;
      _sentinel = null;
      if (sentinel != null) _ignore(() => sentinel.release());
    }
  }

  static JSFunction _listenVisibility() {
    final handler = ((web.Event _) {
      if (web.document.visibilityState == 'visible') _acquire();
    }).toJS;
    web.document.addEventListener('visibilitychange', handler);
    return handler;
  }

  static Future<void> _acquire() async {
    if (!_wanted || _sentinel != null || _requesting || !canKeepScreenOn) {
      return;
    }
    if (web.document.visibilityState != 'visible') return;
    _requesting = true;
    try {
      final sentinel =
          await web.window.navigator.wakeLock.request('screen').toDart;
      if (!_wanted) {
        _ignore(() => sentinel.release());
        return;
      }
      _sentinel = sentinel;
      sentinel.onrelease = ((web.Event _) {
        if (identical(_sentinel, sentinel)) _sentinel = null;
      }).toJS;
    } catch (_) {
      // Denegado (p. ej. modo de bajo consumo): la pantalla se apaga como
      // siempre.
    } finally {
      _requesting = false;
    }
  }

  static void _ignore(JSPromise<JSAny?> Function() call) {
    try {
      call().toDart.catchError((Object _) => null);
    } catch (_) {}
  }
}
