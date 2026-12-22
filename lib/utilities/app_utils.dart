import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/constants/app_constants.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/utilities/platform_utils.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

BorderRadius getItemBorderRadius(
  int index,
  int totalLength, {
  bool hasItemsBefore = false,
  bool hasItemsAfter = false,
}) {
  // Determine if this item is the absolute top or absolute bottom of the visual block
  final isAbsoluteFirst = index == 0 && !hasItemsBefore;
  final isAbsoluteLast = index == totalLength - 1 && !hasItemsAfter;

  if (isAbsoluteFirst && isAbsoluteLast) {
    return commonCustomBarRadius; // Single item in the entire block
  } else if (isAbsoluteFirst) {
    return commonCustomBarRadiusFirst; // Top of the block
  } else if (isAbsoluteLast) {
    return commonCustomBarRadiusLast; // Bottom of the block
  }
  return BorderRadius.zero; // Default for middle items
}

ValueKey<int> listItemKey(String scope, int index, [Object? item]) {
  return ValueKey<int>(Object.hash(scope, index, item));
}

/// Reads a stored/decoded `List` of maps back into typed maps, dropping any
/// entry that is not a map. Returns an empty list for anything else.
List<Map<String, dynamic>> asMapList(dynamic value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
}

/// Validates if a URL is a YouTube playlist URL
bool isYoutubePlaylistUrl(String url) {
  return _youtubePlaylistRegExp.hasMatch(url);
}

/// Extracts the playlist ID from a YouTube playlist URL
String? extractYoutubePlaylistId(String url) {
  if (!isYoutubePlaylistUrl(url)) {
    return null;
  }

  final match = _youtubePlaylistIdRegExp.firstMatch(url);
  return match?.group(1);
}

double getResponsiveTitleFontSize(Size size) {
  final isDesktop = size.width > 800;
  final isLandscape = size.width > size.height;
  if (isDesktop || isLandscape) return 20;
  if (size.width < 360) return 20;
  if (size.width < 400) return 22;
  return size.height * 0.028;
}

double getResponsiveArtistFontSize(Size size) {
  final isDesktop = size.width > 800;
  final isLandscape = size.width > size.height;
  if (isDesktop || isLandscape) return 14;
  if (size.width < 360) return 14;
  if (size.width < 400) return 15;
  return size.height * 0.018;
}

final RegExp _youtubePlaylistRegExp = RegExp(
  r'^(https?:\/\/)?(www\.|m\.|music\.)?(youtube\.com|youtu\.be)\/.*(list=([a-zA-Z0-9_-]+)).*$',
);

final RegExp _youtubePlaylistIdRegExp = RegExp('[&?]list=([a-zA-Z0-9_-]+)');

bool isSponsorshipAnnouncementUrl(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase();
  return host != null && (host == 'ko-fi.com' || host.endsWith('.ko-fi.com'));
}

/// Formats a [monthKey] (e.g. "2026-06") into a locale-aware month label
/// such as "June 2026". Falls back to [monthKey] if parsing fails.
String formatMonthPeriodLabel(Locale locale, String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;

  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null) return monthKey;

  final label = DateFormat.yMMMM(locale.toString())
      .format(DateTime(year, month));
  return label.isEmpty
      ? monthKey
      : '${label[0].toUpperCase()}${label.substring(1)}';
}

AudioOnlyStreamInfo? selectAudioOnlyStreamForQuality(
  List<AudioOnlyStreamInfo> availableSources,
) {
  final res = selectAudioStreamForQuality(availableSources);
  return res is AudioOnlyStreamInfo ? res : null;
}

AudioStreamInfo? selectAudioStreamForQuality(
  Iterable<AudioStreamInfo> availableSources, {
  bool preferLowestBitrate = false,
}) {
  final list = availableSources.toList();
  if (list.isEmpty) return null;

  final compatibleSources = _filterCompatibleAudioSources(list);

  final List<AudioStreamInfo> selectionPool;
  if (compatibleSources.isNotEmpty) {
    selectionPool = List<AudioStreamInfo>.from(compatibleSources);
  } else if (isApplePlatform || isWindowsPlatform) {
    // On iOS/macOS and Windows, fallback only to streams with mp4/m4a container, avoiding WebM entirely
    selectionPool = list
        .where((s) {
          final c = s.container.name.toLowerCase();
          return c == 'mp4' || c == 'm4a';
        })
        .toList();
    if (selectionPool.isEmpty) {
      return null;
    }
  } else {
    selectionPool = List<AudioStreamInfo>.from(list);
  }

  selectionPool.sort((a, b) => b.bitrate.compareTo(a.bitrate));

  if (preferLowestBitrate || lowDataMode.value) {
    return selectionPool.last;
  }

  final qualitySetting = audioQualitySetting.value;

  if (qualitySetting == 'low') {
    return selectionPool.last;
  } else if (qualitySetting == 'medium') {
    return selectionPool[(selectionPool.length - 1) ~/ 2];
  }

  return selectionPool.first;
}

List<AudioStreamInfo> _filterCompatibleAudioSources(
  List<AudioStreamInfo> sources,
) {
  return sources
      .where((stream) => _audioCompatibilityScore(stream) >= 2)
      .toList();
}

int _audioCompatibilityScore(AudioStreamInfo stream) {
  final codec = stream.audioCodec.toLowerCase();
  final container = stream.container.name.toLowerCase();

  if (_isDolbyCodec(codec)) {
    return 0;
  }

  // Apple's AVPlayer (iOS / macOS) and Windows Media Foundation (just_audio_windows)
  // only natively support AAC (mp4a), MP3, ALAC.
  // WebM container and Opus/Vorbis codecs are NOT supported natively by AVPlayer or standard Windows MF.
  if (isApplePlatform || isWindowsPlatform) {
    if ((codec.contains('mp4a') || codec.contains('aac')) &&
        (container == 'mp4' || container == 'm4a')) {
      return 3;
    }
    if (codec.contains('mp3') || container == 'mp3') {
      return 2;
    }
    return 0;
  }

  if ((codec.contains('mp4a') || codec.contains('aac')) &&
      (container == 'mp4' || container == 'm4a')) {
    return 3;
  }

  if (codec.contains('opus') || codec.contains('vorbis')) {
    return 2;
  }

  return 1;
}

bool _isDolbyCodec(String codec) {
  return codec.contains('ec-3') ||
      codec.contains('ac-3') ||
      codec.contains('eac3') ||
      codec.contains('dolby');
}

/// Identifies which [YoutubeApiClient] generated a googlevideo.com stream URL.
YoutubeApiClient? youtubeClientFromStreamUrl(String url) {
  final clientName = Uri.tryParse(url)?.queryParameters['c']?.toUpperCase();
  return switch (clientName) {
    'VISIONOS' => YoutubeApiClient.visionOs,
    'IOS' => YoutubeApiClient.ios,
    'ANDROID' => YoutubeApiClient.android,
    'TVHTML5' => YoutubeApiClient.tv,
    _ => null,
  };
}

/// Returns matching HTTP headers (such as User-Agent) required by YouTube's
/// CDN for stream URLs minted by app clients like IOS or ANDROID.
Map<String, String>? streamRequestHeadersForUrl(String url) {
  final client = youtubeClientFromStreamUrl(url);
  if (client == null) return null;
  final headers = clientRequestHeaders(client);
  return headers.isEmpty ? null : headers;
}
