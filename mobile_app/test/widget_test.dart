// Named widget_test.dart on purpose: `flutter create .` would otherwise add
// its default counter-app test, which does not apply to this project.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_attendance/core/utils/formatters.dart';
import 'package:smart_attendance/core/widgets/attendance_widgets.dart';

void main() {
  group('formatPercent', () {
    test('shows a dash when there is no data', () {
      expect(formatPercent(null), '—');
    });
    test('drops .0 and rounds to one decimal', () {
      expect(formatPercent(80), '80%');
      expect(formatPercent(62.5), '62.5%');
      expect(formatPercent(66.6666), '66.7%');
    });
  });

  group('percentOf', () {
    test('is null (not 0) when no classes were conducted', () {
      expect(percentOf(0, 0), isNull);
    });
    test('is present / conducted × 100', () {
      expect(percentOf(15, 24), 62.5);
    });
  });

  group('classesNeededToReach', () {
    test('15 of 24 needs 12 more classes in a row to reach 75%', () {
      // (15 + 12) / (24 + 12) = 27 / 36 = 75%
      expect(
        classesNeededToReach(present: 15, conducted: 24, minPercent: 75),
        12,
      );
    });
    test('already above the target needs 0', () {
      expect(
        classesNeededToReach(present: 26, conducted: 28, minPercent: 75),
        0,
      );
    });
  });

  test('attendanceLevel bands', () {
    expect(attendanceLevel(null, 75), AttendanceLevel.none);
    expect(attendanceLevel(75, 75), AttendanceLevel.good);
    expect(attendanceLevel(70, 75), AttendanceLevel.warning);
    expect(attendanceLevel(60, 75), AttendanceLevel.critical);
  });

  test('validators', () {
    expect(validateEmail(''), isNotNull);
    expect(validateEmail('not-an-email'), isNotNull);
    expect(validateEmail('a@college.edu'), isNull);
    expect(validateNewPassword('short1'), isNotNull);
    expect(validateNewPassword('onlyletters'), isNotNull);
    expect(validateNewPassword('letters123'), isNull);
  });

  testWidgets('hero card shows "—", never 0%, before any class', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AttendanceHeroCard(
          percent: null,
          conducted: 0,
          present: 0,
          minPercent: 75,
        ),
      ),
    ));
    expect(find.text('—'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(find.text('No classes yet'), findsOneWidget);
    expect(find.text('YOUR ATTENDANCE'), findsOneWidget);
  });

  testWidgets('hero card tells a low student how many classes they need',
      (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AttendanceHeroCard(
          percent: 50,
          conducted: 20,
          present: 10,
          minPercent: 75,
        ),
      ),
    ));
    // (10 + 20) / (20 + 20) = 75%
    expect(find.textContaining('20 more classes'), findsOneWidget);
  });
}
