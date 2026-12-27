package older.java.time;

import java.util.Calendar;
import java.util.GregorianCalendar;
import older.java.time.format.DateTimeFormatter;
import older.java.time.temporal.TemporalAccessor;

public final class ZonedDateTime implements TemporalAccessor {
    private final Instant instant;
    private final ZoneId zone;
    private final GregorianCalendar fields;

    ZonedDateTime(Instant instant, ZoneId zone) {
        this.instant = instant;
        this.zone = zone;
        fields = new GregorianCalendar(zone.older());
        fields.setGregorianChange(new java.util.Date(Long.MIN_VALUE));
        fields.setTimeInMillis(instant.toEpochMilli());
    }

    public static ZonedDateTime now() { return Instant.now().atZone(ZoneId.systemDefault()); }

    public Instant toInstant() { return instant; }
    public ZoneId getZone() { return zone; }
    public LocalDate toLocalDate() { return LocalDate.of(getYear(), getMonthValue(), getDayOfMonth()); }
    public int getYear() { return fields.get(Calendar.YEAR); }
    public int getMonthValue() { return fields.get(Calendar.MONTH) + 1; }
    public int getDayOfMonth() { return fields.get(Calendar.DAY_OF_MONTH); }
    public int getHour() { return fields.get(Calendar.HOUR_OF_DAY); }
    public int getMinute() { return fields.get(Calendar.MINUTE); }
    public int getSecond() { return fields.get(Calendar.SECOND); }
    public String format(DateTimeFormatter formatter) { return formatter.format(this); }
}
