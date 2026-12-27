import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

typedef CachedImageLoadingBuilder = Widget Function(
  BuildContext context,
  Widget child,
  ImageChunkEvent? loadingProgress,
);

class CachedImage extends StatelessWidget {
  const CachedImage.network(
    this.imageUrl, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.alignment = Alignment.center,
    this.errorBuilder,
    this.loadingBuilder,
  });

  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Alignment alignment;
  final ImageErrorWidgetBuilder? errorBuilder;
  final CachedImageLoadingBuilder? loadingBuilder;

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      errorWidget: (context, url, error) =>
          errorBuilder?.call(
            context,
            error,
            null,
          ) ??
          const Icon(Icons.broken_image_outlined),
      progressIndicatorBuilder: loadingBuilder == null
          ? null
          : (context, url, progress) => loadingBuilder!(
                context,
                const SizedBox.shrink(),
                ImageChunkEvent(
                  cumulativeBytesLoaded: progress.downloaded,
                  expectedTotalBytes: progress.totalSize,
                ),
              ),
    );
  }
}

class AppCachedImageProvider extends CachedNetworkImageProvider {
  const AppCachedImageProvider(super.url);
}
