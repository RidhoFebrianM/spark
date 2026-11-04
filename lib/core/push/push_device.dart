// Phone notifications (Web Push) for this device. Only the web build supports them; see web/index.html.
export 'push_device_stub.dart' if (dart.library.js_interop) 'push_device_web.dart';
