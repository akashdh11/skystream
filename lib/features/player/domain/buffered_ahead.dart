/// Where the buffered segment of a seek bar should end, as a fraction of the
/// media.
///
/// Clamped to the bar: a buffer that runs past the end of a film is nothing to
/// draw off the edge. [reach] is the place in the media the buffer goes to.
/// Returns null when it is null or the duration is unknown, which is every live
/// stream.
double? bufferedFraction({
  required Duration duration,
  required Duration? reach,
}) {
  if (reach == null || duration <= Duration.zero) return null;
  final fraction = reach.inMicroseconds / duration.inMicroseconds;
  if (!fraction.isFinite) return null;
  return fraction.clamp(0.0, 1.0);
}
