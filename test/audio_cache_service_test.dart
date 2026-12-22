import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musify/constants/clients.dart';
import 'package:musify/services/audio_cache_service.dart';
import 'package:musify/services/common_services.dart';
import 'package:musify/services/io_service.dart';
import 'package:musify/utilities/app_utils.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('musify_audio_cache_test_');
    applicationDirPath = tempDir.path;
    await FilePaths.ensureDirectoriesExist();
  });

  tearDown(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('resolveTempCachedAudioPath validates non-empty cached files', () async {
    const songId = 'cachedTrack1';
    expect(FilePaths.resolveTempCachedAudioPath(songId), isNull);

    final file = File(FilePaths.getTempAudioCachePath(songId));
    await file.writeAsBytes(const []);
    expect(FilePaths.resolveTempCachedAudioPath(songId), isNull);

    await file.writeAsBytes(const [1, 2, 3, 4]);
    expect(FilePaths.resolveTempCachedAudioPath(songId), equals(file.path));
  });

  test('enforceCacheLimits keeps protected upcoming songs and trims oldest', () async {
    final protectedIds = <String>{'keep1', 'keep2'};
    final now = DateTime.now();

    // Create 15 cached files (maxCachedFiles is 12)
    for (var i = 0; i < 13; i++) {
      final f = File(FilePaths.getTempAudioCachePath('old$i'));
      await f.writeAsBytes(List.filled(1024, i));
      await f.setLastModified(now.subtract(Duration(minutes: 20 - i)));
    }
    for (final id in protectedIds) {
      final f = File(FilePaths.getTempAudioCachePath(id));
      await f.writeAsBytes(List.filled(1024, 99));
      await f.setLastModified(now.subtract(const Duration(minutes: 30)));
    }

    await AudioCacheService.instance.enforceCacheLimits(
      protectedYtIds: protectedIds,
    );

    final cacheDir = Directory(
      '$applicationDirPath/${FilePaths.tempAudioCacheDir}',
    );
    final remaining = cacheDir.listSync().whereType<File>().toList();
    expect(remaining.length, equals(AudioCacheService.maxCachedFiles));
    expect(FilePaths.resolveTempCachedAudioPath('keep1'), isNotNull);
    expect(FilePaths.resolveTempCachedAudioPath('keep2'), isNotNull);
    expect(FilePaths.resolveTempCachedAudioPath('old0'), isNull);
  });

  test('clearTempAudioCache deletes temp_audio_cache directory', () async {
    final f = File(FilePaths.getTempAudioCachePath('songToClear'));
    await f.writeAsBytes(const [1, 2, 3]);
    expect(FilePaths.resolveTempCachedAudioPath('songToClear'), isNotNull);

    await AudioCacheService.instance.clearTempAudioCache();
    expect(FilePaths.resolveTempCachedAudioPath('songToClear'), isNull);
  });

  test('isWithinMaxRecommendedDuration enforces 10-minute cap', () {
    expect(
      isWithinMaxRecommendedDuration(const Duration(minutes: 9, seconds: 59)),
      isTrue,
    );
    expect(
      isWithinMaxRecommendedDuration(const Duration(minutes: 10)),
      isTrue,
    );
    expect(
      isWithinMaxRecommendedDuration(const Duration(minutes: 10, seconds: 1)),
      isFalse,
    );
    expect(isWithinMaxRecommendedDuration(null), isTrue);
  });

  test('getPlatformClients promotes preferredClient to first position', () {
    final ordered = getPlatformClients(preferredClient: YoutubeApiClient.ios);
    expect(ordered.first, equals(YoutubeApiClient.ios));
    expect(ordered.length, equals(3));
  });

  test('streamRequestHeadersForUrl extracts matching User-Agent for IOS/ANDROID', () {
    const iosUrl =
        'https://rr1---sn.googlevideo.com/videoplayback?c=IOS&itag=140';
    final iosHeaders = streamRequestHeadersForUrl(iosUrl);
    expect(iosHeaders, isNotNull);
    expect(iosHeaders!['user-agent'], isNotEmpty);

    const unknownUrl = 'https://example.com/audio.mp3';
    expect(streamRequestHeadersForUrl(unknownUrl), isNull);
  });
}
