import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:musify/main.dart' show logger;
import 'package:musify/services/common_services.dart';
import 'package:musify/services/io_service.dart';
import 'package:musify/services/proxy_manager.dart' show ytClient;
import 'package:musify/services/settings_manager.dart';

/// Manages a rolling temporary disk cache for upcoming queue songs so playback
/// remains uninterrupted through cellular dead zones or low-speed connections.
class AudioCacheService {
  AudioCacheService._();

  static final AudioCacheService instance = AudioCacheService._();

  static const int defaultLookahead = 2;
  static const int lowDataLookahead = 1;
  static const int carModeLookahead = 10;

  static const int maxCachedFiles = 12;
  static const int maxCacheBytes = 150 * 1024 * 1024; // 150 MB

  final Set<String> _inFlightYtIds = <String>{};

  bool isCaching(String ytid) => _inFlightYtIds.contains(ytid);

  /// Downloads [songId] into the rolling temp audio cache if not already
  /// downloaded offline or temp-cached.
  Future<bool> cacheSongAudio(
    String songId, {
    bool isLive = false,
    Set<String> protectedYtIds = const {},
  }) async {
    if (kIsWeb ||
        applicationDirPath.isEmpty ||
        songId.isEmpty ||
        isLive ||
        offlineMode.value ||
        isSongAlreadyOffline(songId)) {
      return false;
    }

    final existingPath = FilePaths.resolveTempCachedAudioPath(songId);
    if (existingPath != null) {
      try {
        await File(existingPath).setLastModified(DateTime.now());
      } catch (_) {}
      return true;
    }

    if (!_inFlightYtIds.add(songId)) {
      return false;
    }

    final targetPath = FilePaths.getTempAudioCachePath(songId);
    final partFile = File('$targetPath.part');
    IOSink? sink;

    try {
      await File(targetPath).parent.create(recursive: true);

      final streamInfo = await fetchBestAudioStream(songId).timeout(
        const Duration(seconds: 20),
        onTimeout: () => null,
      );
      if (streamInfo == null) {
        return false;
      }

      final stream = ytClient.videos.streamsClient.get(streamInfo);
      sink = partFile.openWrite();
      await stream.pipe(sink).timeout(const Duration(seconds: 60));
      await sink.flush();
      await sink.close();
      sink = null;

      if (!await partFile.exists() || await partFile.length() <= 0) {
        if (await partFile.exists()) {
          await partFile.delete();
        }
        return false;
      }

      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
      await partFile.rename(targetPath);

      await enforceCacheLimits(protectedYtIds: {...protectedYtIds, songId});
      return true;
    } catch (e, stackTrace) {
      logger.log(
        'Temp audio cache failed for $songId',
        error: e,
        stackTrace: stackTrace,
      );
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await partFile.exists()) {
          await partFile.delete();
        }
      } catch (_) {}
      return false;
    } finally {
      _inFlightYtIds.remove(songId);
    }
  }

  /// Trims the temp audio cache so it stays within [maxCachedFiles] and
  /// [maxCacheBytes], preferring to keep [protectedYtIds] (upcoming queue items).
  Future<void> enforceCacheLimits({
    Set<String> protectedYtIds = const {},
  }) async {
    if (kIsWeb || applicationDirPath.isEmpty) return;

    try {
      final dir = Directory(
        '$applicationDirPath/${FilePaths.tempAudioCacheDir}',
      );
      if (!await dir.exists()) return;

      final entries = <({File file, String ytid, int size, DateTime modified})>[];
      var totalBytes = 0;

      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';

        if (name.endsWith('.part')) {
          try {
            final stat = await entity.stat();
            if (DateTime.now().difference(stat.modified) >
                const Duration(minutes: 10)) {
              await entity.delete();
            }
          } catch (_) {}
          continue;
        }

        if (!name.endsWith(FilePaths.audioExtension)) continue;
        final ytid = name.substring(
          0,
          name.length - FilePaths.audioExtension.length,
        );

        try {
          final stat = await entity.stat();
          totalBytes += stat.size;
          entries.add((
            file: entity,
            ytid: ytid,
            size: stat.size,
            modified: stat.modified,
          ));
        } catch (_) {}
      }

      if (entries.length <= maxCachedFiles && totalBytes <= maxCacheBytes) {
        return;
      }

      // Evict oldest unprotected entries first, then oldest protected if still over cap.
      entries.sort((a, b) {
        final aProtected = protectedYtIds.contains(a.ytid);
        final bProtected = protectedYtIds.contains(b.ytid);
        if (aProtected != bProtected) {
          return aProtected ? 1 : -1;
        }
        return a.modified.compareTo(b.modified);
      });

      var remainingCount = entries.length;
      for (final entry in entries) {
        if (remainingCount <= maxCachedFiles && totalBytes <= maxCacheBytes) {
          break;
        }
        try {
          await entry.file.delete();
          totalBytes -= entry.size;
          remainingCount--;
        } catch (_) {}
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error enforcing temp audio cache limits',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Deletes all files in the rolling temp audio cache.
  Future<void> clearTempAudioCache() async {
    if (kIsWeb || applicationDirPath.isEmpty) return;
    try {
      final dir = Directory(
        '$applicationDirPath/${FilePaths.tempAudioCacheDir}',
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e, stackTrace) {
      logger.log(
        'Error clearing temp audio cache',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }
}
