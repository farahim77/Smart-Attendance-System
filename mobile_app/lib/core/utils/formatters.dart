import 'package:intl/intl.dart';

/// Attendance % = present / conducted × 100.
/// Returns `null` when no classes were conducted (0 ÷ 0 is NOT 0%).
double? percentOf(int present, int conducted) =>
    conducted <= 0 ? null : present * 100 / conducted;

/// `null` → "—", 80.0 → "80%", 62.5 → "62.5%", 66.666 → "66.7%".
String formatPercent(double? percent) {
  if (percent == null) return '—';
  final rounded = (percent * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? '${rounded.toInt()}%'
      : '${rounded.toStringAsFixed(1)}%';
}

enum AttendanceLevel { none, good, warning, critical }

/// good: at/above the minimum; warning: within 10 points below; critical: lower.
AttendanceLevel attendanceLevel(double? percent, double minPercent) {
  if (percent == null) return AttendanceLevel.none;
  if (percent >= minPercent) return AttendanceLevel.good;
  if (percent >= minPercent - 10) return AttendanceLevel.warning;
  return AttendanceLevel.critical;
}

/// How many classes in a row the student must attend to reach [minPercent].
/// Solves (present + n) / (conducted + n) ≥ min / 100 for the smallest n.
int classesNeededToReach({
  required int present,
  required int conducted,
  required double minPercent,
}) {
  if (minPercent >= 100) return present == conducted ? 0 : -1; // unreachable
  final needed =
      (minPercent * conducted - 100 * present) / (100 - minPercent);
  return needed <= 0 ? 0 : needed.ceil();
}

String formatDay(DateTime date) =>
    DateFormat('EEE, d MMM').format(date.toLocal());

String formatTime(DateTime date) => DateFormat.jm().format(date.toLocal());

String formatMonthShort(DateTime date) => DateFormat.MMM().format(date);

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return 'Enter your email';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
    return 'Enter a valid email address';
  }
  return null;
}

/// Same rule the backend enforces: at least 8 characters, a letter and a digit.
String? validateNewPassword(String? value) {
  final v = value ?? '';
  if (v.length < 8) return 'Use at least 8 characters';
  if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
    return 'Include at least one letter and one number';
  }
  return null;
}
