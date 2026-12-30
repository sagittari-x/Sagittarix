import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_kitty/achievement_catalog.dart';

List<Map<String, dynamic>> _pack(String name) => [
  for (final item
      in jsonDecode(File('assets/packs/$name.json').readAsStringSync()) as List)
    Map<String, dynamic>.from(item as Map),
];

void main() {
  test('tasks are complete and stay within the intensity scale', () {
    final tasks = _pack('tasks');
    expect(tasks, isNotEmpty);
    expect(tasks.map((t) => t['title']).toSet(), hasLength(tasks.length));
    for (final task in tasks) {
      expect(task['title'], isNotEmpty);
      expect(task['description'], isNotEmpty);
      expect(task['intensity'], inInclusiveRange(1, 5));
      expect(task['duration_minutes'], greaterThan(0));
    }
  });

  test('rewards use the access values the app understands', () {
    for (final item in _pack('rewards')) {
      expect(item['kind'], anyOf('reward', 'punishment'));
      expect(item['access'], anyOf('any', 'free', 'denial'));
    }
  });

  test('every course has modules', () {
    for (final course in _pack('courses')) {
      expect(course['modules'], isNotEmpty);
    }
  });

  test('trophy ids are unique', () {
    final ids = allAchievements.map((item) => item.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });
}
