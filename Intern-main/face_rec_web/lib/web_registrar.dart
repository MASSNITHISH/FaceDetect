import 'dart:ui_web' as ui;
import 'dart:html' as html;

void registerPlatformView(String viewId, String url) {
  // ignore: undefined_prefixed_name
  ui.platformViewRegistry.registerViewFactory(
    viewId,
    (int viewId) => html.ImageElement()
      ..src = url
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.objectFit = 'cover'
      ..alt = 'Live Camera Stream',
  );
}

/// Opens [url] in a new browser tab (used for CSV export download).
void openUrl(String url) {
  html.window.open(url, '_blank');
}
