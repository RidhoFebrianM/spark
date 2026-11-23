import 'dart:js_interop';

// Defined in web/index.html.
@JS('sparkIsStandalone')
external JSBoolean _isStandalone();

@JS('sparkInstall')
external JSPromise<JSString> _install();

/// False once the app runs from the home screen.
bool get canOfferInstall => !_isStandalone().toDart;

/// 'accepted' | 'dismissed' | 'ios' | 'ios-other' | 'manual' (no install dialog: show instructions instead).
Future<String> promptInstall() async => (await _install().toDart).toDart;
