// Custom loader: no serviceWorkerSettings, so Flutter's own (self-unregistering) worker never takes
// the root scope from sw.js, which carries the push subscription.
{{flutter_js}}
{{flutter_build_config}}
_flutter.loader.load();
