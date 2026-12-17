import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/services/io_service.dart';
import 'package:musify/services/settings_manager.dart';
import 'package:musify/widgets/no_artwork_cube.dart';
import 'package:musify/widgets/spinner.dart';

class SongArtworkWidget extends StatelessWidget {
  const SongArtworkWidget({
    super.key,
    required this.size,
    required this.metadata,
    this.borderRadius = 10.0,
    this.errorWidgetIconSize = 20.0,
  });
  final double size;
  final MediaItem metadata;
  final double borderRadius;
  final double errorWidgetIconSize;

  @override
  Widget build(BuildContext context) {
    final pixelRatio = lowDataMode.value
        ? 1.0
        : MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.5);
    final targetCacheSize = (size * pixelRatio).round().clamp(64, 1024);

    final localArtworkPath = metadata.artUri?.scheme == 'file'
        ? FilePaths.resolveArtworkPath(
            metadata.extras?['artWorkPath']?.toString(),
            metadata.extras?['ytid']?.toString(),
          )
        : null;

    if (localArtworkPath != null) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius),
          child: Image.file(
            File(localArtworkPath),
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) =>
                NullArtworkWidget(iconSize: errorWidgetIconSize, size: size),
          ),
        ),
      );
    }

    final networkArtworkUrl = metadata.artUri?.scheme == 'file'
        ? (metadata.extras?['highResImage']?.toString() ?? '')
        : metadata.artUri.toString();

    if (networkArtworkUrl.isEmpty ||
        networkArtworkUrl == 'null' ||
        !networkArtworkUrl.startsWith('http')) {
      return NullArtworkWidget(iconSize: errorWidgetIconSize, size: size);
    }

    return CachedNetworkImage(
      width: size,
      height: size,
      memCacheWidth: targetCacheSize,
      memCacheHeight: targetCacheSize,
      imageUrl: networkArtworkUrl,
      imageBuilder: (context, imageProvider) => ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image(image: imageProvider, fit: BoxFit.cover),
      ),
      placeholder: (context, url) => const Spinner(),
      errorWidget: (context, url, error) =>
          NullArtworkWidget(iconSize: errorWidgetIconSize, size: size),
    );
  }
}
