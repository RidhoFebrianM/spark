/// Native builds have no Web Push.
String pushStatus() => 'unsupported';

Future<String> enablePushOnDevice() async => 'unsupported';

Future<String> currentPushSubscription() async => '';
