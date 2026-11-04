import 'dart:js_interop';
import 'dart:typed_data';

// Defined in web/index.html.
@JS('sparkDownload')
external void _download(JSString name, JSAny data, [JSString? type]);

bool downloadText(String fileName, String text) {
  _download(fileName.toJS, text.toJS);
  return true;
}

bool downloadBytes(String fileName, Uint8List bytes, String mimeType) {
  _download(fileName.toJS, bytes.toJS, mimeType.toJS);
  return true;
}
