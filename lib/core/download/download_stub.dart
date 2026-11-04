import 'dart:typed_data';

/// False: native builds have no download target.
bool downloadText(String fileName, String text) => false;

bool downloadBytes(String fileName, Uint8List bytes, String mimeType) => false;
