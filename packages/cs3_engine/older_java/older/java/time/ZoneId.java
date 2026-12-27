package older.java.time;

import java.util.TimeZone;

public class ZoneId {
    private final TimeZone zone;

    private ZoneId(TimeZone zone) { this.zone = zone; }

    public static ZoneId systemDefault() { return new ZoneId(TimeZone.getDefault()); }

    public static ZoneId of(String id) {
        TimeZone zone = TimeZone.getTimeZone(id);
        // Android answers GMT for a name it doesn't know, where Java refuses.
        if (zone.getID().equals("GMT") && !id.equals("GMT")) {
            if (!id.equals("Z") && !id.equals("UTC")) throw new DateTimeException("Unknown region ID: " + id);
            zone = TimeZone.getTimeZone("UTC");
        }
        return new ZoneId(zone);
    }

    public String getId() { return zone.getID(); }

    /** Not Java's: for the classes beside this one. */
    public TimeZone older() { return zone; }

    @Override public String toString() { return getId(); }
    @Override public boolean equals(Object other) { return other instanceof ZoneId && ((ZoneId) other).getId().equals(getId()); }
    @Override public int hashCode() { return getId().hashCode(); }
}
