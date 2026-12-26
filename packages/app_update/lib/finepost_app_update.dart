/// Desktop adapters for FinePost's signed application updates.
library;

export 'src/desktop_installers.dart';
export 'src/ed25519.dart' show Ed25519UpdateVerifier, Sha256Stream;
export 'src/github_http.dart';
export 'src/tar_extract.dart';
export 'src/trusted_keys.dart';
export 'src/zip_extract.dart';
