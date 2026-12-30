import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:sagittarix_core/sagittarix_core.dart';

import '../app/velvet_theme.dart';
import '../models/models.dart';

/// Shows a photo, or a quiet placeholder when there is none.
class PhotoView extends StatelessWidget {
  const PhotoView({
    super.key,
    required this.photo,
    this.blurred = false,
    this.alignment = Alignment.center,
  });

  final VelvetPhoto? photo;
  final bool blurred;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final asset = photo?.asset;
    final url = photo?.url;
    Widget fallback(BuildContext _, Object _, StackTrace? _) =>
        const _NoPhoto();
    final Widget image;
    if (asset != null) {
      image = Image.asset(
        asset,
        fit: BoxFit.cover,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: fallback,
      );
    } else if (url != null) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        alignment: alignment,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: fallback,
      );
    } else {
      image = const _NoPhoto();
    }
    if (!blurred) return image;
    return ClipRect(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
        child: image,
      ),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [VelvetColors.surfaceHigh, SagittarixColors.bg],
      ),
    ),
    child: Center(
      child: Icon(
        Icons.visibility_off_outlined,
        color: SagittarixColors.muted,
        size: 30,
      ),
    ),
  );
}

/// Full-screen look at one photo.
void showPhotoViewer(BuildContext context, VelvetPhoto photo) {
  showDialog<void>(
    context: context,
    barrierColor: const Color(0xE6000000),
    builder: (context) => Dialog.fullscreen(
      backgroundColor: Colors.transparent,
      child: Stack(
        children: [
          Center(
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: ClipRRect(
                borderRadius: velvetCardRadius,
                child: PhotoView(photo: photo),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: IconButton(
                tooltip: 'Close',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
