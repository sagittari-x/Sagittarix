import '../models/models.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String formatDay(DateTime date, [DateTime? now]) {
  final today = _day(now ?? DateTime.now());
  final days = DateTime(
    date.year,
    date.month,
    date.day,
    12,
  ).difference(DateTime(today.year, today.month, today.day, 12)).inDays;
  if (days == 0) return 'Today';
  if (days == 1) return 'Tomorrow';
  if (days == -1) return 'Yesterday';
  return '${_weekdays[date.weekday - 1]}, ${date.day} ${_months[date.month - 1]}';
}

String formatClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

String formatAgo(DateTime time, [DateTime? now]) {
  final elapsed = (now ?? DateTime.now()).difference(time);
  if (elapsed.inMinutes < 1) return 'just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours} h ago';
  if (elapsed.inDays < 7) return '${elapsed.inDays} d ago';
  return formatDay(time, now);
}

String formatDistance(double km) =>
    km < 1 ? 'under 1 km' : '${km.round()} km away';

String presenceLabel(Profile p) =>
    p.online ? 'Online now' : 'Active ${formatAgo(p.lastSeen)}';
