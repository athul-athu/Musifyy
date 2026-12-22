import 'package:musify/utilities/platform_utils.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

final customClients = [
  YoutubeApiClient.visionOs,
  YoutubeApiClient.android,
  YoutubeApiClient.ios,
];

/// Returns YouTube API clients ordered for the current platform, placing
/// [preferredClient] first when a recent request succeeded with it.
List<YoutubeApiClient> getPlatformClients({
  YoutubeApiClient? preferredClient,
}) {
  final ordered = (isApplePlatform || isWindowsPlatform)
      ? <YoutubeApiClient>[
          YoutubeApiClient.visionOs,
          YoutubeApiClient.ios,
          YoutubeApiClient.android,
        ]
      : <YoutubeApiClient>[
          YoutubeApiClient.visionOs,
          YoutubeApiClient.android,
          YoutubeApiClient.ios,
        ];

  if (preferredClient != null && ordered.remove(preferredClient)) {
    ordered.insert(0, preferredClient);
  }
  return ordered;
}
