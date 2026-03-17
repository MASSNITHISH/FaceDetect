void registerPlatformView(String viewId, String host) {
  // No-op on mobile
}

/// No-op on mobile/desktop (CSV download is browser-only).
void openUrl(String url) {
  // No-op on non-web platforms
}
