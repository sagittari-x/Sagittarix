import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_kitty/main.dart';

List<dynamic> _pack(String name) =>
    jsonDecode(File('assets/packs/$name.json').readAsStringSync()) as List;

TaskItem _task(String title, {bool enabled = true, double weight = 1}) =>
    TaskItem.fromJson({
      'id': 'mine',
      'title': title,
      'description': 'old words',
      'category': 'Custom',
      'intensity': 2,
      'weight': weight,
      'enabled': enabled,
    });

void main() {
  test('a starter task under its old title gets the new text and keeps '
      'its settings', () {
    final result = applyStarterTexts(
      LocalAppData(
        tasks: [_task('Three true compliments', enabled: false, weight: 3)],
      ),
      tasks: _pack('tasks'),
      rewards: _pack('rewards'),
    );
    final task = result.data.tasks.single;
    expect(result.changed, 1);
    expect(task.title, 'Three filthy compliments');
    expect(task.description, isNot('old words'));
    expect(task.id, 'mine');
    expect(task.enabled, isFalse);
    expect(task.weight, 3);
  });

  test('own tasks and up-to-date tasks are left alone', () {
    final starter = TaskItem.fromJson({
      ...Map<String, dynamic>.from(_pack('tasks').first as Map),
      'id': 'x',
    });
    final data = LocalAppData(tasks: [_task('My own task'), starter]);
    final result = applyStarterTexts(
      data,
      tasks: _pack('tasks'),
      rewards: _pack('rewards'),
    );
    expect(result.changed, 0);
    expect(identical(result.data, data), isTrue);
  });

  test('former titles never point at two different items', () {
    for (final name in ['tasks', 'rewards']) {
      final seen = <String, String>{};
      for (final raw in _pack(name)) {
        final item = raw as Map;
        final kind = item['kind'] ?? '';
        for (final title in [
          item['title'] as String,
          ...((item['former_titles'] as List?) ?? const []).cast<String>(),
        ]) {
          final key = '$kind|${title.trim().toLowerCase()}';
          expect(
            seen[key] ?? item['title'],
            item['title'],
            reason: '$name: "$title"',
          );
          seen[key] = item['title'] as String;
        }
      }
    }
  });

  test('course texts follow the pack and progress stays', () {
    final course = AcademyCourse(
      id: 'c',
      title: 'Kitten Basics',
      description: 'old',
      modules: const [
        AcademyModule(
          id: 'm',
          title: 'Name and persona',
          description: 'old',
          done: true,
        ),
      ],
    );
    final result = applyStarterTexts(
      LocalAppData(academyCourses: [course]),
      tasks: _pack('tasks'),
      rewards: _pack('rewards'),
      courses: _pack('courses'),
    );
    final updated = result.data.academyCourses.single;
    expect(result.changed, 1);
    expect(updated.description, isNot('old'));
    expect(updated.modules.single.description, isNot('old'));
    expect(updated.modules.single.done, isTrue);
  });

  test('an old install gets the dirty description and the safety apart', () {
    final old = TaskItem.fromJson({
      'id': 'p',
      'title': 'Put in a plug',
      'description': 'Insert it slowly. Use plenty of water-based lube, go '
          'slow and stop if it hurts.',
      'category': 'Anal',
    });
    final result = applyStarterTexts(
      LocalAppData(tasks: [old]),
      tasks: _pack('tasks'),
      rewards: _pack('rewards'),
    );
    final task = result.data.tasks.single;
    expect(result.changed, 1);
    expect(task.description, isNot(contains('lube')));
    expect(task.safety, contains('lube'));
    expect(TaskItem.fromJson(task.toJson()).safety, task.safety);
  });
}
