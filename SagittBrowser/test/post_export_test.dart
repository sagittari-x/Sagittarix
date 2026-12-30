import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/data/post_export.dart';
import 'package:sagitt_browser/models/post.dart';

Post filePost(int id, {String? url, String sample = ''}) => Post(
  sourceId: 'danbooru',
  id: id,
  previewUrl: '',
  sampleUrl: sample,
  fileUrl: url ?? 'https://cdn.test/$id.png?download=1',
  width: 1,
  height: 1,
  rating: Rating.general,
  score: 0,
  tags: const {},
  fileExt: 'jpg',
);

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('post_export_'));
  tearDown(() => dir.deleteSync(recursive: true));

  List<String> files() =>
      [for (final f in dir.listSync()) f.uri.pathSegments.last]..sort();

  PostExport export(List<Post> posts, http.Client client) => PostExport(
    posts: posts,
    target: DirectoryExportTarget(dir),
    client: client,
  );

  final ok = MockClient((_) async => http.Response('image', 200));

  test('names files by source, id and the extension of the link', () {
    expect(exportFileName(filePost(1)), 'danbooru_1.png');
    expect(exportFileName(filePost(2, url: 'https://cdn.test/raw')),
        'danbooru_2.jpg');
    expect(
      exportFileName(
        filePost(3, url: '', sample: 'https://cdn.test/s.webp'),
      ),
      'danbooru_3.webp',
    );
  });

  test('saves every post and leaves no partial files', () async {
    final job = export([filePost(1), filePost(2), filePost(3)], ok);
    await job.run();

    expect(files(), ['danbooru_1.png', 'danbooru_2.png', 'danbooru_3.png']);
    expect(job.progress.value.saved, 3);
    expect(job.progress.value.finished, isTrue);
    expect(File('${dir.path}/danbooru_1.png').readAsStringSync(), 'image');
  });

  test('skips files saved by an earlier export', () async {
    File('${dir.path}/danbooru_1.png').writeAsStringSync('kept');
    final requested = <Uri>[];
    final job = export(
      [filePost(1), filePost(2)],
      MockClient((r) async {
        requested.add(r.url);
        return http.Response('image', 200);
      }),
    );
    await job.run();

    expect(requested, hasLength(1));
    expect(job.progress.value.skipped, 1);
    expect(job.progress.value.saved, 1);
    expect(File('${dir.path}/danbooru_1.png').readAsStringSync(), 'kept');
  });

  test('counts failures, keeps going and writes nothing for them', () async {
    final job = export(
      [filePost(1), filePost(2, url: ''), filePost(3)],
      MockClient(
        (r) async => r.url.path.contains('1.png')
            ? http.Response('gone', 404)
            : http.Response('image', 200),
      ),
    );
    await job.run();

    expect(files(), ['danbooru_3.png']);
    expect(job.progress.value.failed, 2);
    expect(job.progress.value.saved, 1);
    expect(job.progress.value.firstError, isNotNull);
  });

  test('an interrupted download leaves no file behind', () async {
    final job = export(
      [filePost(1)],
      MockClient.streaming((_, _) async {
        final body = StreamController<List<int>>();
        body.add([1, 2, 3]);
        body.addError(const SocketException('connection lost'));
        unawaited(body.close());
        return http.StreamedResponse(body.stream, 200);
      }),
    );
    await job.run();

    expect(files(), isEmpty);
    expect(job.progress.value.failed, 1);
    expect(job.progress.value.firstError, 'connection lost');
  });

  test('cancelling stops the queue and is not a failure', () async {
    late PostExport job;
    job = export(
      [for (var i = 1; i <= 20; i++) filePost(i)],
      MockClient((_) async {
        job.cancel();
        return http.Response('image', 200);
      }),
    );
    await job.run();

    final p = job.progress.value;
    expect(p.cancelled, isTrue);
    expect(p.finished, isTrue);
    expect(p.failed, 0);
    expect(p.processed, lessThan(20));
  });
}
