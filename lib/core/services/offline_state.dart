/// Estado del modo sin conexión (service worker propio, `web/sw.js`).
enum OfflineState {
  /// Un service worker controla la app: ya guardó todo lo necesario.
  ready,

  /// Se está preparando (primera visita) o esta build no lo usa.
  preparing,

  /// El navegador no tiene service workers.
  unsupported,
}
