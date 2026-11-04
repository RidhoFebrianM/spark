// "Download aplikasi" = install the web app to the home screen (PWA). Only the web build can offer it.
export 'install_prompt_stub.dart' if (dart.library.js_interop) 'install_prompt_web.dart';
