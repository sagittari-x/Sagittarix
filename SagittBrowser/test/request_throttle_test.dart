import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sagitt_browser/api/booru_client.dart';
import 'package:sagitt_browser/models/booru_source.dart';

/// A server whose answers the test releases by hand.
class SlowServer {
  final calls = <Uri>[];
  final _pending = <Completer<http.Response>>[];

  late final client = MockClient((req) {
    calls.add(req.url);
    final c = Completer<http.Response>();
    _pending.add(c);
    return c.future;
  });

  void answerAll([String body = '[]']) {
    for (final c in _pending) {
      if (!c.isCompleted) c.complete(http.Response(body, 200));
    }
    _pending.clear();
  }
}

final source = BooruSource.builtIns.firstWhere(
  (s) => s.engine == BooruEngine.danbooru,
);

Uri url(String q) => Uri.parse('${source.api}/posts.json?tags=$q');

Future<void> settle() =>
    Future<void>.delayed(const Duration(milliseconds: 600));

void main() {
  late SlowServer server;
  late BooruClient api;

  setUp(() {
    RequestThrottle.reset();
    BooruClient.clearCache();
    server = SlowServer();
    api = BooruClient.of(
      source,
      const SourceCredentials(),
      client: server.client,
    );
  });

  tearDown(() => server.answerAll());

  test('a cancelled request leaves the queue and is never sent', () async {
    // Fill both slots.
    unawaited(api.getText(url('a')));
    unawaited(api.getText(url('b')));
    await settle();
    expect(server.calls, hasLength(2));

    final token = CancelToken();
    final stale = api.getText(url('stale'), cancel: token);
    final fresh = api.getText(url('fresh'));
    token.cancel();
    await expectLater(
      stale,
      throwsA(
        isA<BooruException>().having((e) => e.cancelled, 'cancelled', true),
      ),
    );

    server.answerAll();
    await settle();
    expect(server.calls.map((u) => u.queryParameters['tags']), [
      'a',
      'b',
      'fresh',
    ]);
    server.answerAll();
    expect(await fresh, '[]');
  });

  test('tag lookups never take the last slot from searches', () async {
    unawaited(api.getText(url('bg1'), background: true));
    unawaited(api.getText(url('bg2'), background: true));
    await settle();
    // Only one background request runs at a time…
    expect(server.calls.map((u) => u.queryParameters['tags']), ['bg1']);

    // …so a search starts right away instead of waiting behind them.
    unawaited(api.getText(url('search')));
    await settle();
    expect(server.calls.map((u) => u.queryParameters['tags']), [
      'bg1',
      'search',
    ]);
  });

  test('a full background queue drops its oldest lookups', () async {
    unawaited(api.getText(url('running'), background: true));
    await settle();
    final dropped = api.getText(url('old0'), background: true);
    for (var i = 1; i <= RequestThrottle.maxBackgroundQueue; i++) {
      unawaited(
        api.getText(url('old$i'), background: true).catchError((_) => ''),
      );
    }
    await expectLater(
      dropped,
      throwsA(
        isA<BooruException>().having((e) => e.cancelled, 'cancelled', true),
      ),
    );
    expect(
      RequestThrottle.forHost(Uri.parse(source.api).host).queued,
      RequestThrottle.maxBackgroundQueue,
    );
  });

  test('a repeated request is answered from the cache', () async {
    final first = api.getText(url('cached'));
    await settle();
    server.answerAll('[1]');
    expect(await first, '[1]');
    expect(await api.getText(url('cached')), '[1]');
    expect(server.calls, hasLength(1));
  });

  test('identical requests share one call; one caller cancelling does not '
      'cancel the other', () async {
    final token = CancelToken();
    final a = api.getText(url('same'), cancel: token);
    final b = api.getText(url('same'));
    await settle();
    expect(server.calls, hasLength(1));

    token.cancel();
    await expectLater(a, throwsA(isA<BooruException>()));
    server.answerAll('[2]');
    expect(await b, '[2]');
  });
}
