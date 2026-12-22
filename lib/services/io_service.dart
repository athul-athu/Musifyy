import 'dart:io';

late String applicationDirPath;

class FilePaths {
  // File extensions
  static const String audioExtension = '.m4a';
  static const String artworkExtension = '.jpg';

  // Directory names
  static const String tracksDir = 'tracks';
  static const String artworksDir = 'artworks';
  static const String tempAudioCacheDir = 'temp_audio_cache';

  // Get full paths for various file types
  static String getAudioPath(String songId) {
    return '$applicationDirPath/$tracksDir/$songId$audioExtension';
  }

  static String getArtworkPath(String songId) {
    return '$applicationDirPath/$artworksDir/$songId$artworkExtension';
  }

  static String getTempAudioCachePath(String songId) {
    return '$applicationDirPath/$tempAudioCacheDir/$songId$audioExtension';
  }

  /// Returns the temp-cached audio path for [songId] if it exists and is non-empty.
  static String? resolveTempCachedAudioPath(String? songId) {
    if (songId == null || songId.isEmpty || applicationDirPath.isEmpty) {
      return null;
    }
    final file = File(getTempAudioCachePath(songId));
    try {
      if (file.existsSync() && file.lengthSync() > 0) {
        return file.path;
      }
    } catch (_) {}
    return null;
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
    final tempCacheDirectory = Directory(
      '$applicationDirPath/$tempAudioCacheDir',
    );

    if (!await tracksDirectory.exists()) {
      await tracksDirectory.create(recursive: true);
    }

    if (!await artworksDirectory.exists()) {
      await artworksDirectory.create(recursive: true);
    }

    if (!await tempCacheDirectory.exists()) {
      await tempCacheDirectory.create(recursive: true);
    }
  }
}
