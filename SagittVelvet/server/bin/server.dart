import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart';
import 'package:velvet_server/api.dart';
import 'package:velvet_server/pg_store.dart';
import 'package:velvet_server/seed.dart';

/// DATABASE_URL: postgresql://user:pass@host:5432/db?sslmode=disable
/// PORT: defaults to 8080. VELVET_SEED=1 adds the test accounts once.
Future<void> main() async {
  final url = Platform.environment['DATABASE_URL'];
  if (url == null || url.isEmpty) {
    stderr.writeln('Set DATABASE_URL.');
    exit(64);
  }
  final store = PgStore(url);
  await _retry(store.init);
  if (Platform.environment['VELVET_SEED'] == '1') await seed(store);

  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addHandler(VelvetApi(store).handler);
  final server = await serve(handler, InternetAddress.anyIPv4, port);
  stdout.writeln('Velvet API on :${server.port}');
}

/// Postgres may still be starting when the container comes up.
Future<void> _retry(Future<void> Function() action) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return await action();
    } catch (e) {
      if (attempt == 15) rethrow;
      stderr.writeln('Database not ready ($e), retrying…');
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }
}
