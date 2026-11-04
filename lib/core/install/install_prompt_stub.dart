/// Native builds are already installed apps.
bool get canOfferInstall => false;

Future<String> promptInstall() async => 'manual';
