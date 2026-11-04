// Saving a generated file (report CSV, attendance PDF, QR image). Only the web build can; native builds are not shipped.
export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
