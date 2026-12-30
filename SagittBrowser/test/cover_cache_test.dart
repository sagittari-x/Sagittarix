import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/models/post.dart';
import 'package:sagitt_browser/widgets/cover_image.dart';

Post cover(int id, {String ext = 'jpg', String source = 'danbooru'}) => Post(
  sourceId: source,
  id: id,
  previewUrl: 'https://img.test/preview/$id.jpg',
  sampleUrl: 'https://img.test/sample/$id.jpg',
  fileUrl: 'https://img.test/original/$id.$ext',
  width: 4000,
  height: 3000,
  rating: Rating.general,
  score: 0,
  tags: const {},
  fileExt: ext,
);

void main() {
  late Directory dir;
  late List<Uri> requests;
  var fail = false;

  final client = MockClient((req) async {
    requests.add(req.url);
    if (fail) return http.Response('nope', 500);
    return http.Response.bytes(List.filled(1024, 7), 200);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('covers_test');
    CoverCache.directory = dir;
    requests = [];
    fail = false;
  });

  tearDown(() => dir.delete(recursive: true));

  test('downloads the original once and keeps it on disk', () async {
    final f = await CoverCache.file(cover(1), client: client);
    expect(f, isNotNull);
    expect(await f!.length(), 1024);
    expect(f.path, endsWith('danbooru_1.jpg'));
    expect(requests.single.path, '/original/1.jpg');

    // Same post again: no new request.
    await CoverCache.file(cover(1), client: client);
    expect(requests, hasLength(1));
  });

  test('a failed download leaves no file and is retried later', () async {
    fail = true;
    expect(await CoverCache.file(cover(2), client: client), isNull);
    expect(dir.listSync(), isEmpty);

    fail = false;
    final f = await CoverCache.file(cover(2), client: client);
    expect(f, isNotNull);
    expect(requests, hasLength(2));
  });

  test('videos use the sample image, not the video file', () {
    expect(CoverCache.fullUrl(cover(3, ext: 'mp4')), contains('/sample/'));
    expect(CoverCache.fullUrl(cover(3)), contains('/original/'));
  });

  test('prune removes covers no folder uses', () async {
    await CoverCache.file(cover(4), client: client);
    await CoverCache.file(cover(5, ext: 'png'), client: client);
    await CoverCache.prune([cover(5, ext: 'png')]);
    final names = [for (final f in dir.listSync()) f.uri.pathSegments.last];
    expect(names, ['danbooru_5.png']);

    // A pruned cover is downloaded again when needed.
    await CoverCache.file(cover(4), client: client);
    expect(requests.where((u) => u.path == '/original/4.jpg'), hasLength(2));
  });
}
