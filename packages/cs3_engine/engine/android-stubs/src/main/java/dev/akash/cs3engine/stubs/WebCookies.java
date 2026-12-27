package dev.akash.cs3engine.stubs;

import java.net.URI;
import java.time.DateTimeException;
import java.time.Instant;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Cookie jar behind the {@code android.webkit.CookieManager} stand-in, by the domain each cookie is for: a host's own,
 * or a Set-Cookie line's Domain, or the domain a page's browser reports. A request's cookies are its host's and its
 * parent domains', as Android's store answers, the parent domains' first; one set as {@code Secure} is an https
 * request's alone. Cloudflare clearances the host WebView solves land here too (see WebClearanceStore), and so do
 * extension pages' cookies (JvmPages).
 */
public final class WebCookies {
    private static final Map<String, Map<String, Value>> BY_DOMAIN = new ConcurrentHashMap<>();

    private static final class Value {
        final String text;
        final boolean secure;

        Value(String text, boolean secure) {
            this.text = text;
            this.secure = secure;
        }
    }

    private WebCookies() {}

    static String host(String url) {
        try {
            String host = URI.create(url.trim()).getHost();
            return (host != null ? host : url).toLowerCase(Locale.ROOT);
        } catch (IllegalArgumentException e) {
            return url.toLowerCase(Locale.ROOT);
        }
    }

    private static String domain(String domain) {
        String d = domain.trim().toLowerCase(Locale.ROOT);
        return d.startsWith(".") ? d.substring(1) : d;
    }

    /** The cookies a request to {@code url} carries, or null when there are none. */
    public static String get(String url) {
        String host = host(url);
        boolean https = url.trim().regionMatches(true, 0, "https:", 0, 6);
        List<String> domains = new ArrayList<>();
        for (String domain : BY_DOMAIN.keySet()) {
            if (host.equals(domain) || host.endsWith("." + domain)) domains.add(domain);
        }
        // Parent domains first, then the host's own: a fixed order, whatever the map's.
        domains.sort(Comparator.comparingInt(String::length));
        Map<String, String> out = new LinkedHashMap<>();
        for (String domain : domains) {
            Map<String, Value> cookies = BY_DOMAIN.get(domain);
            if (cookies == null) continue;
            synchronized (cookies) {
                cookies.forEach((name, value) -> {
                    if (https || !value.secure) out.put(name, value.text);
                });
            }
        }
        if (out.isEmpty()) return null;
        StringBuilder sb = new StringBuilder();
        out.forEach((k, v) -> sb.append(sb.length() == 0 ? "" : "; ").append(k).append('=').append(v));
        return sb.toString();
    }

    /**
     * A Set-Cookie line for {@code url}: kept for its Domain attribute when that covers the host, else for the host, and
     * for https alone when it says {@code Secure}. One whose time is over takes the cookie of that name and domain away,
     * as Android's store does: {@code name=; Max-Age=0} is how one is removed.
     */
    public static void set(String url, String cookieLine) {
        String[] parts = cookieLine.split(";");
        String pair = parts[0];
        int eq = pair.indexOf('=');
        if (eq <= 0) return;
        String host = host(url);
        String domain = host;
        boolean secure = false;
        Boolean overByAge = null;
        boolean overByDate = false;
        for (int i = 1; i < parts.length; i++) {
            String attribute = parts[i].trim();
            if (attribute.equalsIgnoreCase("secure")) secure = true;
            if (attribute.regionMatches(true, 0, "max-age=", 0, 8)) overByAge = isOver(attribute.substring(8).trim());
            if (attribute.regionMatches(true, 0, "expires=", 0, 8)) overByDate = isPast(attribute.substring(8).trim());
            if (!attribute.regionMatches(true, 0, "domain=", 0, 7)) continue;
            String covered = domain(attribute.substring(7));
            if (!covered.isEmpty() && (host.equals(covered) || host.endsWith("." + covered))) domain = covered;
        }
        String name = pair.substring(0, eq).trim();
        // Max-Age wins over Expires (RFC 6265, 5.3).
        if (overByAge != null ? overByAge : overByDate) {
            Map<String, Value> cookies = BY_DOMAIN.get(domain);
            if (cookies != null) cookies.remove(name);
            return;
        }
        put(domain, name, new Value(pair.substring(eq + 1).trim(), secure));
    }

    /** Whether a Max-Age of {@code seconds} is over at once, or null when it is no number: then it says nothing. */
    private static Boolean isOver(String seconds) {
        try {
            return Long.parseLong(seconds) <= 0;
        } catch (NumberFormatException e) {
            return null;
        }
    }

    /** Whether an Expires {@code date} has passed; one that can't be read says nothing. */
    private static boolean isPast(String date) {
        try {
            // Some sites write 01-Jan-1970.
            return ZonedDateTime.parse(date.replace('-', ' '), DateTimeFormatter.RFC_1123_DATE_TIME).toInstant().isBefore(Instant.now());
        } catch (DateTimeException e) {
            return false;
        }
    }

    /** A page's cookie, for the {@code domain} its browser reports, and for https alone when {@code secure}. */
    public static void setFor(String domain, String name, String value, boolean secure) {
        put(domain(domain), name, new Value(value, secure));
    }

    private static void put(String domain, String name, Value value) {
        Map<String, Value> cookies = BY_DOMAIN.computeIfAbsent(domain, d -> Collections.synchronizedMap(new LinkedHashMap<>()));
        cookies.put(name, value);
    }

    public static boolean isEmpty() {
        return BY_DOMAIN.isEmpty();
    }

    public static void clear() {
        BY_DOMAIN.clear();
    }
}
