import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/sagittarix_core.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory dir;
  late String path;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    dir = await Directory.systemTemp.createTemp('sagittarix_read');
    path = '${dir.path}${Platform.pathSeparator}t.db';
    debugUseSagittarixDatabaseAt(path);
  });

  tearDown(() async {
    debugDefaultTargetPlatformOverride = null;
    debugUseSagittarixDatabaseAt('${dir.path}${Platform.pathSeparator}x.db');
  });

  test('reads a key another component wrote', () async {
    final puppy = await openSagittarixComponent(
      'puppy',
      name: 'sagitt.puppy',
      version: 1,
    );
    await puppy.setString('state', '{"x":1}');
    expect(await readSagittarixDocument('puppy', 'state'), '{"x":1}');
  });

  test('missing component returns null and registers nothing', () async {
    await openSagittarixComponent('widgets', name: 'w', version: 1);
    expect(await readSagittarixDocument('nope', 'k'), isNull);
    final db = sqlite3.open(path);
    final rows = db.select(
      "SELECT count(*) AS n FROM sagittarix_components WHERE id = 'nope'",
    );
    db.close();
    expect(rows.first['n'], 0);
  });

  test('invalid component id is rejected', () async {
    expect(
      () => readSagittarixDocument('x; DROP TABLE y', 'k'),
      throwsArgumentError,
    );
  });

  test('data version changes after a write from another connection', () async {
    await openSagittarixComponent('puppy', name: 'p', version: 1);
    final before = await sagittarixDataVersion();
    final other = sqlite3.open(path);
    other.execute(
      "INSERT INTO puppy_kv (key, value, updated_at) VALUES ('a', 'b', 'now')",
    );
    other.close();
    expect(await sagittarixDataVersion(), isNot(before));
  });
}
