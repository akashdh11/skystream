/// [at], when something airs or aired, in the time of this device.
///
/// TMDB, ani.zip and most add-ons know a day and no time, and write it as
/// midnight UTC. Such a day begins at midnight here: taken for a time it would
/// be the evening before in America. Any other date in UTC is a time.
DateTime airTimeHere(DateTime at) {
  if (!at.isUtc) return at;
  final isDay = at == DateTime.utc(at.year, at.month, at.day);
  return isDay ? DateTime(at.year, at.month, at.day) : at.toLocal();
}
