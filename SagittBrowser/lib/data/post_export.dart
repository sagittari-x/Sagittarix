import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../api/booru_client.dart';
import '../models/post.dart';

/// The web has no folders an app could write to.
bool get postExportSupported => !kIsWeb;

/// The file saved for a post: the original, else the sample.
String exportUrl(Post p) => p.fileUrl.isNotEmpty ? p.fileUrl : p.sampleUrl;

/// Stable per post, so a repeated export recognizes what it already saved.
String exportFileName(Post p) {
  final fromUrl = RegExp(r'\.([a-zA-Z0-9]{2,5})$')
      .firstMatch(Uri.tryParse(exportUrl(p))?.path ?? '')
      ?.group(1);
  final ext = (fromUrl ?? p.fileExt)
      .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
      .toLowerCase();
  final source = p.sourceId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return ext.isEmpty ? '${source}_${p.id}' : '${source}_${p.id}.$ext';
}

/// A folder picked by the user that finished files are placed in.
abstract class ExportTarget {
  /// The folder's name for the user.
  String get label;

  /// Names of the non-empty files already in the folder.
  Future<Set<String>> existingFiles();

  /// Where the download of [name] is written until it is complete.
  Future<File> tempFile(String name);

  /// Moves the complete download into the folder as [name].
  Future<void> commit(File temp, String name);
}

/// A plain folder on disk (desktop).
class DirectoryExportTarget implements ExportTarget {
  DirectoryExportTarget(this.directory);

  final Directory directory;

  String _path(String name) =>
      '${directory.path}${Platform.pathSeparator}$name';

  @override
  String get label => directory.path;

  @override
  Future<Set<String>> existingFiles() async => {
    await for (final f in directory.list())
      if (f is File && await f.length() > 0) f.uri.pathSegments.last,
  };

  // Next to the target, so the final rename stays on one drive.
  @override
  Future<File> tempFile(String name) async => File(_path('$name.part'));

  @override
  Future<void> commit(File temp, String name) async {
    await temp.rename(_path(name));
  }
}

/// A folder granted through Android's system picker. Apps can't write to it
/// with file paths, so MainActivity copies finished downloads into it.
class AndroidExportTarget implements ExportTarget {
  AndroidExportTarget(this.treeUri);

  static const _channel = MethodChannel('sagitt_browser/export');

  static Future<AndroidExportTarget?> pick() async {
    final uri = await _channel.invokeMethod<String>('pickFolder');
    return uri == null ? null : AndroidExportTarget(uri);
  }

  final String treeUri;

  @override
  String get label {
    final id = Uri.decodeComponent(treeUri.split('/').last);
    return id.substring(id.indexOf(':') + 1);
  }

  @override
  Future<Set<String>> existingFiles() async {
    final names = await _channel.invokeListMethod<String>('listFiles', {
      'tree': treeUri,
    });
    return {...?names};
  }

  @override
  Future<File> tempFile(String name) async {
    final cache = await getTemporaryDirectory();
    final dir = await Directory(
      '${cache.path}${Platform.pathSeparator}post_export',
    ).create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$name.part');
  }

  @override
  Future<void> commit(File temp, String name) async {
    await _channel.invokeMethod<void>('saveFile', {
      'tree': treeUri,
      'name': name,
      'path': temp.path,
    });
    await temp.delete();
  }
}

/// Asks the user for a folder; null when they back out.
Future<ExportTarget?> pickExportTarget() async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidExportTarget.pick();
  }
  final path = await getDirectoryPath(confirmButtonText: 'Save here');
  return path == null ? null : DirectoryExportTarget(Directory(path));
}

@immutable
class ExportProgress {
  const ExportProgress({
    required this.total,
    this.saved = 0,
    this.skipped = 0,
    this.failed = 0,
    this.finished = false,
    this.cancelled = false,
    this.firstError,
  });

  final int total;
  final int saved;

  /// Already in the folder from an earlier export.
  final int skipped;
  final int failed;
  final bool finished;
  final bool cancelled;
  final String? firstError;

  int get processed => saved + skipped + failed;

  ExportProgress copyWith({
    int? saved,
    int? skipped,
    int? failed,
    bool? finished,
    bool? cancelled,
    String? firstError,
  }) => ExportProgress(
    total: total,
    saved: saved ?? this.saved,
    skipped: skipped ?? this.skipped,
    failed: failed ?? this.failed,
    finished: finished ?? this.finished,
    cancelled: cancelled ?? this.cancelled,
    firstError: this.firstError ?? firstError,
  );
}

/// Downloads [posts] into [target], a few at a time. Files are streamed to
/// disk (originals and videos can be large) and appear in the folder only
/// when complete, so running the export again continues where it stopped.
class PostExport {
  PostExport({
    required this.posts,
    required this.target,
    http.Client? client,
    this.urlOf = exportUrl,
    this.nameOf = exportFileName,
  }) : _client = client ?? http.Client(),
       progress = ValueNotifier(ExportProgress(total: posts.length));

  static const _parallel = 3;
  static const _idleTimeout = Duration(seconds: 60);

  final List<Post> posts;
  final ExportTarget target;

  /// Which file of a post is downloaded, and the name it is saved under
  /// (the original by default; offline collections also keep previews).
  final String Function(Post) urlOf;
  final String Function(Post) nameOf;
  final ValueNotifier<ExportProgress> progress;
  final http.Client _client;
  bool _cancelled = false;

  /// Stops the export; the downloads under way are dropped.
  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    progress.value = progress.value.copyWith(cancelled: true);
    _client.close();
  }

  Future<void> run() async {
    try {
      final existing = await target.existingFiles();
      final queue = posts.iterator;
      Future<void> worker() async {
        while (!_cancelled && queue.moveNext()) {
          await _save(queue.current, existing);
        }
      }

      await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
    } catch (e) {
      progress.value = progress.value.copyWith(firstError: _describe(e));
    }
    _client.close();
    progress.value = progress.value.copyWith(finished: true);
  }

  Future<void> _save(Post post, Set<String> existing) async {
    final name = nameOf(post);
    if (existing.contains(name)) {
      progress.value = progress.value.copyWith(
        skipped: progress.value.skipped + 1,
      );
      return;
    }
    File? temp;
    try {
      final url = urlOf(post);
      if (url.isEmpty) throw const _ExportError('a post has no file link');
      final request = http.Request('GET', Uri.parse(url))
        ..headers.addAll(requestHeaders);
      final response = await _client.send(request).timeout(_idleTimeout);
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        throw _ExportError('the server answered ${response.statusCode}');
      }
      temp = await target.tempFile(name);
      final sink = temp.openWrite();
      try {
        await sink.addStream(response.stream.timeout(_idleTimeout));
        await sink.close();
      } catch (_) {
        // Release the file, but report what broke the download.
        await sink.close().catchError((Object _) {});
        rethrow;
      }
      if (await temp.length() == 0) {
        throw const _ExportError('the server sent an empty file');
      }
      await target.commit(temp, name);
      progress.value = progress.value.copyWith(saved: progress.value.saved + 1);
    } catch (e) {
      // A cancelled download fails on purpose.
      if (_cancelled) return;
      debugPrint('SagittBrowser: could not export ${post.key}: $e');
      progress.value = progress.value.copyWith(
        failed: progress.value.failed + 1,
        firstError: _describe(e),
      );
    } finally {
      await _deleteQuietly(temp);
    }
  }

  static Future<void> _deleteQuietly(File? file) async {
    try {
      if (file != null && await file.exists()) await file.delete();
    } catch (e) {
      debugPrint('SagittBrowser: could not remove ${file?.path}: $e');
    }
  }

  static String _describe(Object e) => switch (e) {
    _ExportError(:final message) => message,
    TimeoutException() => 'the download timed out',
    SocketException(:final message) => message,
    PlatformException(:final message) => message ?? e.code,
    FileSystemException(:final message, :final osError) =>
      osError?.message ?? message,
    http.ClientException(:final message) => message,
    _ => '$e',
  };
}

class _ExportError implements Exception {
  const _ExportError(this.message);

  final String message;

  @override
  String toString() => message;
}
