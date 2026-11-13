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

/// "today", "yesterday", "9 Nov", or "9 Nov 2025" for [date] as seen at [now], in local time.
String relativeDate(DateTime date, DateTime now) {
  final day = date.toLocal();
  final today = now.toLocal();
  final daysAgo = _calendarDay(today).difference(_calendarDay(day)).inDays;
  if (daysAgo == 0) return 'today';
  if (daysAgo == 1) return 'yesterday';
  final short = '${day.day} ${_months[day.month - 1]}';
  return day.year == today.year ? short : '$short ${day.year}';
}

DateTime _calendarDay(DateTime t) => DateTime.utc(t.year, t.month, t.day);
