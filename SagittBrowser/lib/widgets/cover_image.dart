import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../api/booru_client.dart';
import '../models/post.dart';
import 'post_grid.dart';

/// Full-size images of folder covers, kept on disk so a cover is downloaded
/// once instead of on every start (originals are often several MB).
///
/// Files live in `<app support>/covers/`; [prune] removes the ones no folder
/// uses any more. Not used on the web (no file system): there the cover is
/// loaded from the network like any other image.
class CoverCache {
  CoverCache._();

  static final _pending = <String, Future<File?>>{};
  static final _client = http.Client();
  static Future<Directory>? _dir;

  /// Overrides the folder (tests).
  @visibleForTesting
  static set directory(Directory d) => _dir = Future.value(d);

  static Future<Directory> _folder() =>
      _dir ??= getApplicationSupportDirectory().then(
        (d) => Directory('${d.path}${Platform.pathSeparator}covers'),
      );

  /// The full image for a cover: the original file, or the sample for
  /// videos (a video file can not be shown as an image).
  static String fullUrl(Post p) {
    if (!p.isVideo && p.fileUrl.isNotEmpty) return p.fileUrl;
    return p.sampleUrl.isNotEmpty ? p.sampleUrl : p.previewUrl;
  }

  static String _fileName(Post p) {
    final url = fullUrl(p);
    final ext = RegExp(r'\.([a-zA-Z0-9]{2,5})(?:\?|$)')
        .firstMatch(url)
        ?.group(1)
        ?.toLowerCase();
    final safeSource = p.sourceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${safeSource}_${p.id}.${ext ?? 'img'}';
  }

  /// The cover on disk, downloading it the first time; null when it could
  /// not be fetched (the caller then shows the network image).
  static Future<File?> file(Post p, {http.Client? client}) {
    if (kIsWeb) return Future.value();
    final name = _fileName(p);
    return _pending[name] ??= _download(p, name, client).then((f) {
      if (f == null) _pending.remove(name); // let a later view retry
      return f;
    });
  }

  static Future<File?> _download(
    Post p,
    String name,
    http.Client? client,
  ) async {
    try {
      final dir = await _folder();
      final target = File('${dir.path}${Platform.pathSeparator}$name');
      if (await target.exists() && await target.length() > 0) return target;
      await dir.create(recursive: true);
      final res = await (client ?? _client)
          .get(Uri.parse(fullUrl(p)), headers: requestHeaders)
          .timeout(const Duration(seconds: 60));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      // Written next to the target and renamed, so a half-written file is
      // never taken for a finished one.
      final part = File('${target.path}.part');
      await part.writeAsBytes(res.bodyBytes, flush: true);
      return await part.rename(target.path);
    } catch (e) {
      debugPrint('SagittBrowser: cover download failed: $e');
      return null;
    }
  }

  /// Deletes cached covers of posts not in [keep].
  static Future<void> prune(Iterable<Post> keep) async {
    if (kIsWeb) return;
    try {
      final dir = await _folder();
      if (!await dir.exists()) return;
      final names = {for (final p in keep) _fileName(p)};
      await for (final f in dir.list()) {
        final name = f.uri.pathSegments.last;
        if (f is File && !names.contains(name)) {
          _pending.remove(name);
          await f.delete();
        }
      }
    } catch (e) {
      debugPrint('SagittBrowser: could not clean the cover cache: $e');
    }
  }
}

/// A folder cover in full resolution: the thumbnail shows at once, the full
/// image (from [CoverCache]) fades in over it. It is decoded at the size it
/// is shown at, so a large original does not take much memory.
class CoverImage extends StatefulWidget {
  const CoverImage(this.post, {super.key});

  final Post post;

  @override
  State<CoverImage> createState() => _CoverImageState();
}

class _CoverImageState extends State<CoverImage> {
  late Future<File?> _file;

  @override
  void initState() {
    super.initState();
    _file = CoverCache.file(widget.post);
  }

  @override
  void didUpdateWidget(CoverImage old) {
    super.didUpdateWidget(old);
    if (old.post.key != widget.post.key) _file = CoverCache.file(widget.post);
  }

  /// Decode size that still covers [box] after BoxFit.cover cropping.
  ImageProvider _sized(ImageProvider image, Size box, double dpr) {
    final p = widget.post;
    if (box.isEmpty || !box.isFinite || p.width <= 0 || p.height <= 0) {
      return image;
    }
    final wider = p.width / p.height > box.width / box.height;
    return wider
        ? ResizeImage(
            image,
            height: (box.height * dpr).ceil(),
            policy: ResizeImagePolicy.fit,
          )
        : ResizeImage(
            image,
            width: (box.width * dpr).ceil(),
            policy: ResizeImagePolicy.fit,
          );
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final box = c.biggest;
        Widget full(ImageProvider provider) => Image(
          image: _sized(provider, box, dpr),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) => sync
              ? child
              : AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 320),
                  child: child,
                ),
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            NetImage(widget.post.previewUrl),
            if (kIsWeb)
              full(
                NetworkImage(
                  CoverCache.fullUrl(widget.post),
                  headers: requestHeaders,
                ),
              )
            else
              FutureBuilder<File?>(
                future: _file,
                builder: (context, snap) {
                  final f = snap.data;
                  if (f == null) return const SizedBox.shrink();
                  return full(FileImage(f));
                },
              ),
          ],
        );
      },
    );
  }
}
