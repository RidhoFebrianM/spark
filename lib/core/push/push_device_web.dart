import 'dart:js_interop';

// Defined in web/index.html.
@JS('sparkPushStatus')
external JSString _status();

@JS('sparkEnablePush')
external JSPromise<JSString> _enable();

@JS('sparkPushSubscription')
external JSPromise<JSString> _current();

/// 'default' | 'granted' | 'denied' | 'unsupported' | 'ios-install'.
String pushStatus() => _status().toDart;

/// Asks permission and subscribes; call from a tap. Subscription JSON, or a [pushStatus] value on failure.
Future<String> enablePushOnDevice() async => (await _enable().toDart).toDart;

/// This device's subscription JSON, or '' when there is none.
Future<String> currentPushSubscription() async => (await _current().toDart).toDart;
