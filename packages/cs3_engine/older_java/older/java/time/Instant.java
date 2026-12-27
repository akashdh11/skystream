package older.java.time;

import older.java.time.temporal.TemporalAccessor;

/** To the millisecond, as Android 7 counts. */
public final class Instant implements TemporalAccessor, Comparable<Instant> {
    private final long millis;

    private Instant(long millis) { this.millis = millis; }

    public static Instant now() { return new Instant(System.currentTimeMillis()); }
    public static Instant ofEpochMilli(long millis) { return new Instant(millis); }
    public static Instant ofEpochSecond(long seconds) { return new Instant(Math.multiplyExact(seconds, 1000L)); }

    public long toEpochMilli() { return millis; }
    public long getEpochSecond() { return Math.floorDiv(millis, 1000L); }
    public ZonedDateTime atZone(ZoneId zone) { return new ZonedDateTime(this, zone); }

    @Override public int compareTo(Instant other) { return Long.compare(millis, other.millis); }
    @Override public boolean equals(Object other) { return other instanceof Instant && ((Instant) other).millis == millis; }
    @Override public int hashCode() { return Long.hashCode(millis); }
    @Override public String toString() {
        return older.java.time.format.DateTimeFormatter.older(millis % 1000 == 0 ? "yyyy-MM-dd'T'HH:mm:ss'Z'" : "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", millis, "UTC");
    }
}
