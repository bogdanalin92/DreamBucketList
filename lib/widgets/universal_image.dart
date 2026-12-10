import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../services/cloud_image_service.dart';

/// A widget that displays an image from either a network URL, local file path, or asset path.
///
/// This widget automatically detects the image source type and uses the appropriate
/// image loading method with optimized caching.
class UniversalImage extends StatelessWidget {
  /// The path to the image, which can be a network URL, local file path, or asset path.
  final String imagePath;

  /// How to inscribe the image into the space allocated during layout.
  final BoxFit? fit;

  /// The width to which the image should be constrained.
  final double? width;

  /// The height to which the image should be constrained.
  final double? height;

  /// A widget to display while the image is loading.
  final Widget? placeholder;

  /// A widget to display when there's an error loading the image.
  final Widget? errorWidget;

  /// The scale to display the image at.
  final double scale;

  const UniversalImage({
    Key? key,
    required this.imagePath,
    this.fit,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
    this.scale = 1.0,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Decode at the displayed width only: setting both cache dimensions
    // squashes non-square images, and a fixed small size blurs wide ones.
    // Aspect lookups: a keyboard inset change must not rebuild every image.
    final shown =
        (width != null && width!.isFinite)
            ? width!
            : MediaQuery.sizeOf(context).width;
    final decoded = (shown * MediaQuery.devicePixelRatioOf(context)).round();
    // Flutter rejects a cache width of 0 (zero width, or before layout):
    // decode at full size instead.
    final cacheWidth = decoded > 0 ? decoded : null;
    // Use RepaintBoundary to isolate this widget's rendering from its parent
    return RepaintBoundary(child: _buildImage(cacheWidth));
  }

  Widget _buildImage(int? cacheWidth) {
    if (imagePath.startsWith('http://') || imagePath.startsWith('https://')) {
      return _buildNetworkImage(cacheWidth);
    } else if (CloudImageService.isCloudImage(imagePath)) {
      return _buildCloudImage(cacheWidth);
    } else if (imagePath.startsWith('assets/')) {
      return Image.asset(
        imagePath,
        fit: fit,
        width: width,
        height: height,
        scale: scale,
        cacheWidth: cacheWidth,
        errorBuilder: _onError,
        frameBuilder: _fadeIn,
      );
    } else {
      return _buildFileImage(imagePath, cacheWidth);
    }
  }

  Widget _onError(BuildContext context, Object error, StackTrace? stack) =>
      _errorBox();

  /// Keeps the image's size on failure so nothing below it jumps.
  Widget _errorBox() => SizedBox(
    width: width,
    height: height,
    child: errorWidget ?? const Icon(Icons.error),
  );

  static Widget _fadeIn(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    if (wasSynchronouslyLoaded) return child;
    return AnimatedOpacity(
      opacity: frame != null ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      child: child,
    );
  }

  /// Shared images stored in Firestore, cached on the device after first load.
  Widget _buildCloudImage(int? cacheWidth) => _CloudImage(
    path: imagePath,
    builder: (snapshot) {
      if (snapshot.hasError) return _errorBox();
      if (!snapshot.hasData) {
        // Keep the final size while resolving so nothing below jumps.
        return SizedBox(width: width, height: height, child: placeholder);
      }
      return _buildFileImage(snapshot.data!.path, cacheWidth);
    },
  );

  Widget _buildNetworkImage(int? cacheWidth) {
    return CachedNetworkImage(
      imageUrl: imagePath,
      fit: fit,
      width: width,
      height: height,
      memCacheWidth: cacheWidth,
      fadeOutDuration: const Duration(milliseconds: 300),
      fadeInDuration: const Duration(milliseconds: 300),
      placeholder:
          (context, url) =>
              placeholder ?? const Center(child: CircularProgressIndicator()),
      errorWidget: (context, url, error) => _errorBox(),
      maxWidthDiskCache: 800, // Limit disk cache width
      maxHeightDiskCache: 800, // Limit disk cache height
    );
  }

  Widget _buildFileImage(String path, int? cacheWidth) {
    // No exists() round trip: a missing file reaches errorBuilder, and a
    // rebuild (any setState above) neither re-checks the disk nor collapses
    // the image to zero height, which made content below it jump.
    return Image.file(
      File(path),
      fit: fit,
      width: width,
      height: height,
      scale: scale,
      cacheWidth: cacheWidth,
      errorBuilder: _onError,
      frameBuilder: _fadeIn,
    );
  }
}

/// Resolves a cloud image once per path; a parent rebuild reuses the future
/// instead of starting over from the placeholder.
class _CloudImage extends StatefulWidget {
  const _CloudImage({required this.path, required this.builder});

  final String path;
  final Widget Function(AsyncSnapshot<File>) builder;

  @override
  State<_CloudImage> createState() => _CloudImageState();
}

class _CloudImageState extends State<_CloudImage> {
  late Future<File> _file = CloudImageService().resolve(widget.path);

  @override
  void didUpdateWidget(_CloudImage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _file = CloudImageService().resolve(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<File>(
    future: _file,
    builder: (_, snapshot) => widget.builder(snapshot),
  );
}
