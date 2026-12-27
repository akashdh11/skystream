package older.java.time;

import java.util.Calendar;
import java.util.GregorianCalendar;
import java.util.TimeZone;
import older.java.time.format.DateTimeFormatter;
import older.java.time.temporal.TemporalAccessor;

public final class LocalDate implements TemporalAccessor, Comparable<LocalDate> {
    private static final long DAY = 86_400_000L;
    private final long day;

    private LocalDate(long day) { this.day = day; }

    private static GregorianCalendar calendar() {
        GregorianCalendar calendar = new GregorianCalendar(TimeZone.getTimeZone("UTC"));
        calendar.setGregorianChange(new java.util.Date(Long.MIN_VALUE));
        calendar.clear();
        return calendar;
    }

    private GregorianCalendar fields() {
        GregorianCalendar calendar = calendar();
        calendar.setTimeInMillis(day * DAY);
        return calendar;
    }

    private static LocalDate of(GregorianCalendar calendar) { return new LocalDate(Math.floorDiv(calendar.getTimeInMillis(), DAY)); }

    public static LocalDate now() { return ZonedDateTime.now().toLocalDate(); }
    public static LocalDate ofEpochDay(long day) { return new LocalDate(day); }

    public static LocalDate of(int year, int month, int dayOfMonth) {
        GregorianCalendar calendar = calendar();
        calendar.setLenient(false);
        calendar.set(year, month - 1, dayOfMonth);
        try {
            return of(calendar);
        } catch (IllegalArgumentException e) {
            throw new DateTimeException("Invalid date " + year + "-" + month + "-" + dayOfMonth);
        }
    }

    private LocalDate plus(int field, long amount) {
        GregorianCalendar calendar = fields();
        calendar.add(field, Math.toIntExact(amount));
        return of(calendar);
    }

    public LocalDate plusDays(long days) { return new LocalDate(Math.addExact(day, days)); }
    public LocalDate minusDays(long days) { return new LocalDate(Math.subtractExact(day, days)); }
    public LocalDate plusMonths(long months) { return plus(Calendar.MONTH, months); }
    public LocalDate minusMonths(long months) { return plus(Calendar.MONTH, -months); }
    public LocalDate plusYears(long years) { return plus(Calendar.YEAR, years); }
    public LocalDate minusYears(long years) { return plus(Calendar.YEAR, -years); }

    public long toEpochDay() { return day; }
    public int getYear() { return fields().get(Calendar.YEAR); }
    public int getMonthValue() { return fields().get(Calendar.MONTH) + 1; }
    public int getDayOfMonth() { return fields().get(Calendar.DAY_OF_MONTH); }
    public String format(DateTimeFormatter formatter) { return formatter.format(this); }

    @Override public int compareTo(LocalDate other) { return Long.compare(day, other.day); }
    @Override public boolean equals(Object other) { return other instanceof LocalDate && ((LocalDate) other).day == day; }
    @Override public int hashCode() { return Long.hashCode(day); }
    @Override public String toString() { return DateTimeFormatter.ISO_DATE.format(this); }
}
