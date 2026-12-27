package older.java.time.format;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.GregorianCalendar;
import java.util.Locale;
import java.util.TimeZone;
import older.java.time.DateTimeException;
import older.java.time.Instant;
import older.java.time.LocalDate;
import older.java.time.ZoneId;
import older.java.time.ZonedDateTime;
import older.java.time.temporal.TemporalAccessor;

/** Over SimpleDateFormat: the letters that mean the same there. Another one is refused, as Java refuses one it doesn't know. */
public final class DateTimeFormatter {
    public static final DateTimeFormatter ISO_DATE = new DateTimeFormatter(null, Locale.ROOT, null);
    public static final DateTimeFormatter ISO_LOCAL_DATE = new DateTimeFormatter("yyyy-MM-dd", Locale.ROOT, null);

    /** Null: a date, and its zone's distance where it has one. */
    private final String pattern;
    private final Locale locale;
    private final ZoneId zone;

    private DateTimeFormatter(String pattern, Locale locale, ZoneId zone) {
        this.pattern = pattern;
        this.locale = locale;
        this.zone = zone;
    }

    public static DateTimeFormatter ofPattern(String pattern) { return ofPattern(pattern, Locale.getDefault(Locale.Category.FORMAT)); }

    public static DateTimeFormatter ofPattern(String pattern, Locale locale) {
        StringBuilder same = new StringBuilder();
        boolean quoted = false;
        for (int i = 0; i < pattern.length(); i++) {
            char c = pattern.charAt(i);
            if (c == '\'') quoted = !quoted;
            boolean letter = !quoted && (c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z');
            if (letter && c == 'u') c = 'y';
            if (letter && "yMdHhmsSEazZX".indexOf(c) < 0) throw new IllegalArgumentException("Unknown pattern letter: " + c);
            same.append(c);
        }
        String unquoted = same.toString().replaceAll("'[^']*'", "");
        if (unquoted.contains("S") && !unquoted.replaceAll("[^S]", "").equals("SSS")) throw new IllegalArgumentException("Only SSS: " + pattern);
        return new DateTimeFormatter(same.toString(), locale, null);
    }

    public DateTimeFormatter withZone(ZoneId zone) { return new DateTimeFormatter(pattern, locale, zone); }
    public DateTimeFormatter withLocale(Locale locale) { return new DateTimeFormatter(pattern, locale, zone); }

    public String format(TemporalAccessor time) {
        if (time instanceof LocalDate) {
            String words = pattern == null ? "yyyy-MM-dd" : pattern;
            if (words.replaceAll("'[^']*'", "").matches(".*[HhmsSazZX].*")) throw new DateTimeException("Unsupported field: a date has no time");
            return older(words, ((LocalDate) time).toEpochDay() * 86_400_000L, "UTC", locale);
        }
        ZoneId at = zone;
        Instant instant;
        if (time instanceof ZonedDateTime) {
            instant = ((ZonedDateTime) time).toInstant();
            if (at == null) at = ((ZonedDateTime) time).getZone();
        } else {
            instant = (Instant) time;
            if (at == null) throw new DateTimeException("Unsupported field: an instant has no date without a zone");
        }
        return older(pattern == null ? "yyyy-MM-ddXXX" : pattern, instant.toEpochMilli(), at.getId(), locale);
    }

    /** Not Java's: for the classes beside this one. */
    public static String older(String pattern, long millis, String zone) { return older(pattern, millis, zone, Locale.ROOT); }

    private static String older(String pattern, long millis, String zone, Locale locale) {
        SimpleDateFormat format = new SimpleDateFormat(pattern, locale);
        GregorianCalendar calendar = new GregorianCalendar(TimeZone.getTimeZone(zone), locale);
        calendar.setGregorianChange(new Date(Long.MIN_VALUE));
        format.setCalendar(calendar);
        return format.format(new Date(millis));
    }
}
