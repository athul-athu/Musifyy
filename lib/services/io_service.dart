import 'dart:io';

late String applicationDirPath;

class FilePaths {
  // File extensions
  static const String audioExtension = '.m4a';
  static const String artworkExtension = '.jpg';

  // Directory names
  static const String tracksDir = 'tracks';
  static const String artworksDir = 'artworks';

  // Get full paths for various file types
  static String getAudioPath(String songId) {
    return '$applicationDirPath/$tracksDir/$songId$audioExtension';
  }

  static String getArtworkPath(String songId) {
    return '$applicationDirPath/$artworksDir/$songId$artworkExtension';
  }

  /// Resolves an existing local audio file path, recovering from iOS sandbox
  /// container UUID changes on app updates/reinstalls.
  static String? resolveAudioPath(String? storedPath, String? songId) {
    return _resolveLocalFilePath(
      storedPath: storedPath,
      songId: songId,
      subDir: tracksDir,
      defaultBuilder: getAudioPath,
    );
  }

  /// Resolves an existing local artwork file path, recovering from iOS sandbox
  /// container UUID changes on app updates/reinstalls.
  static String? resolveArtworkPath(String? storedPath, String? songId) {
    return _resolveLocalFilePath(
      storedPath: storedPath,
      songId: songId,
      subDir: artworksDir,
      defaultBuilder: getArtworkPath,
    );
  }

  static String? _resolveLocalFilePath({
    required String? storedPath,
    required String? songId,
    required String subDir,
    required String Function(String) defaultBuilder,
  }) {
    if (storedPath != null && storedPath.isNotEmpty) {
      if (File(storedPath).existsSync()) {
        return storedPath;
      }
      final fileName = storedPath.split(RegExp(r'[/\\]')).last;
      if (fileName.isNotEmpty) {
        final relocated = '$applicationDirPath/$subDir/$fileName';
        if (File(relocated).existsSync()) {
          return relocated;
        }
      }
    }

    if (songId != null && songId.isNotEmpty) {
      final expected = defaultBuilder(songId);
      if (File(expected).existsSync()) {
        return expected;
      }
    }

    return null;
  }

  // Ensure directories exist
  static Future<void> ensureDirectoriesExist() async {
    final tracksDirectory = Directory('$applicationDirPath/$tracksDir');
    final artworksDirectory = Directory('$applicationDirPath/$artworksDir');

    if (!await tracksDirectory.exists()) {
      await tracksDirectory.create(recursive: true);
    }

    if (!await artworksDirectory.exists()) {
      await artworksDirectory.create(recursive: true);
    }
  }
}
