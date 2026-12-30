/// Reminder machinery shared by the Sagittarix apps: the reminder model, the
/// Android / iOS notification scheduler and the Windows corner popup.
///
/// Kept out of `sagittarix_core.dart` because it needs notification and
/// window plugins.
library;

export 'src/reminders/reminders.dart';
