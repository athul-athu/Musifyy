import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/io_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('musify_ios_path_test_');
    applicationDirPath = tempDir.path;
    await FilePaths.ensureDirectoriesExist();
    Hive.init(tempDir.path);
    await Hive.openBox('settings');
    await Hive.openBox('user');
    await Hive.openBox('userNoBackup');
    await Hive.openBox('cache');
  });

  tearDownAll(() async {
    try {
      await Hive.close();
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('recovers offline audio and artwork paths after iOS container UUID change', () async {
    const songId = 'iosTestSong123';
    final currentAudio = File(FilePaths.getAudioPath(songId));
    final currentArtwork = File(FilePaths.getArtworkPath(songId));
    await currentAudio.writeAsBytes([1, 2, 3, 4]);
    await currentArtwork.writeAsBytes([5, 6, 7, 8]);

    const staleAudioPath =
        '/var/mobile/Containers/Data/Application/OLD-UUID-1111/Documents/tracks/$songId.m4a';
    const staleArtworkPath =
        '/var/mobile/Containers/Data/Application/OLD-UUID-1111/Documents/artworks/$songId.jpg';

    expect(
      FilePaths.resolveAudioPath(staleAudioPath, songId),
      equals(currentAudio.path),
    );
    expect(
      FilePaths.resolveArtworkPath(staleArtworkPath, songId),
      equals(currentArtwork.path),
    );

    userOfflineSongs.value = [
      {
        'ytid': songId,
        'title': 'Test Song',
        'audioPath': staleAudioPath,
        'artworkPath': staleArtworkPath,
      },
    ];

    repairOfflineSongPaths();

    final repaired = getOfflineSongByYtid(songId);
    expect(repaired['audioPath'], equals(currentAudio.path));
    expect(repaired['artworkPath'], equals(currentArtwork.path));
  });
}
