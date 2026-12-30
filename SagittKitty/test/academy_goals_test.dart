import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagitt_kitty/main.dart';

AcademyCourse _course({required bool allDone}) => AcademyCourse(
  id: 'c',
  title: 'Denial Mastery',
  description: '',
  modules: [
    const AcademyModule(id: 'm1', title: 'One', description: '', done: true),
    AcademyModule(id: 'm2', title: 'Two', description: '', done: allDone),
  ],
);

void main() {
  test('goals survive saving and loading', () {
    final goal = AcademyGoal(
      id: 'g',
      title: 'A week denied',
      note: 'No coming until Sunday',
      courseId: 'c',
      dueAt: DateTime(2026, 12, 1, 23, 59),
      xp: 120,
      penalty: 'Fifty spanks',
    );
    final data = LocalAppData.fromJson(
      jsonDecode(jsonEncode(LocalAppData(academyGoals: [goal]).toJson()))
          as Map<String, dynamic>,
    );
    final loaded = data.academyGoals.single;
    expect(loaded.title, 'A week denied');
    expect(loaded.note, 'No coming until Sunday');
    expect(loaded.courseId, 'c');
    expect(loaded.dueAt, DateTime(2026, 12, 1, 23, 59));
    expect(loaded.xp, 120);
    expect(loaded.penalty, 'Fifty spanks');
    expect(loaded.done, isFalse);
  });

  test('a goal is overdue only while open and past its deadline', () {
    final goal = AcademyGoal(id: 'g', title: 'x', dueAt: DateTime(2026, 1, 1));
    expect(goal.overdue(DateTime(2025, 12, 31)), isFalse);
    expect(goal.overdue(DateTime(2026, 1, 2)), isTrue);
    expect(
      goal.withDone(DateTime(2026, 1, 3)).overdue(DateTime(2026, 2, 1)),
      isFalse,
    );
  });

  test('a course goal follows its course and its XP follows the goal', () {
    const goal = AcademyGoal(
      id: 'g',
      title: 'Finish it',
      courseId: 'c',
      xp: 50,
    );
    final open = LocalAppData(
      xp: 100,
      academyCourses: [_course(allDone: false)],
      academyGoals: const [goal],
    );
    expect(debugSettleCourseGoals(open).academyGoals.single.done, isFalse);
    expect(debugSettleCourseGoals(open).xp, 100);

    final reached = debugSettleCourseGoals(
      open.copyWith(academyCourses: [_course(allDone: true)]),
    );
    expect(reached.academyGoals.single.done, isTrue);
    expect(reached.xp, 150);

    // Undoing a module opens the goal again and takes the XP back.
    final reopened = debugSettleCourseGoals(
      reached.copyWith(academyCourses: [_course(allDone: false)]),
    );
    expect(reopened.academyGoals.single.done, isFalse);
    expect(reopened.xp, 100);
  });

  test('goals without a course are left to her', () {
    const goal = AcademyGoal(id: 'g', title: 'Free use weekend', xp: 80);
    final data = LocalAppData(
      academyCourses: [_course(allDone: true)],
      academyGoals: const [goal],
    );
    expect(debugSettleCourseGoals(data).academyGoals.single.done, isFalse);
  });

  test('starter course titles are unique and every module has XP', () {
    final courses = jsonDecode(
      File('assets/packs/courses.json').readAsStringSync(),
    ) as List;
    final titles = [for (final course in courses) course['title']];
    expect(titles.toSet(), hasLength(titles.length));
    for (final course in courses) {
      for (final module in course['modules'] as List) {
        expect(module['xp'], greaterThan(0));
      }
    }
  });
}
