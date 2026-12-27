package older.java.util;

/** Over Android's own Base64, as strict as Java's: it refuses what Android's passes over. */
public class Base64 {
    private Base64() {}

    public static Encoder getEncoder() { return new Encoder(false, true); }
    public static Encoder getUrlEncoder() { return new Encoder(true, true); }
    public static Decoder getDecoder() { return new Decoder(false, false); }
    public static Decoder getUrlDecoder() { return new Decoder(true, false); }
    public static Decoder getMimeDecoder() { return new Decoder(false, true); }

    private static final java.nio.charset.Charset LATIN = java.nio.charset.Charset.forName("ISO-8859-1");

    public static class Encoder {
        private final boolean url, padded;

        Encoder(boolean url, boolean padded) { this.url = url; this.padded = padded; }

        public Encoder withoutPadding() { return new Encoder(url, false); }

        public byte[] encode(byte[] bytes) {
            return android.util.Base64.encode(bytes, android.util.Base64.NO_WRAP
                | (url ? android.util.Base64.URL_SAFE : 0) | (padded ? 0 : android.util.Base64.NO_PADDING));
        }

        public String encodeToString(byte[] bytes) { return new String(encode(bytes), LATIN); }
    }

    public static class Decoder {
        private final boolean url, mime;

        Decoder(boolean url, boolean mime) { this.url = url; this.mime = mime; }

        public byte[] decode(byte[] text) {
            if (!mime) {
                int letters = text.length;
                while (letters > 0 && letters > text.length - 2 && text[letters - 1] == '=') letters--;
                for (int i = 0; i < letters; i++) {
                    if (!isLetter(text[i])) throw new IllegalArgumentException("Illegal base64 character " + Integer.toString(text[i], 16));
                }
                if (letters < text.length && text.length % 4 != 0) throw new IllegalArgumentException("Input byte array has wrong 4-byte ending unit");
            }
            return android.util.Base64.decode(text, url ? android.util.Base64.URL_SAFE : android.util.Base64.DEFAULT);
        }

        public byte[] decode(String text) { return decode(text.getBytes(LATIN)); }

        private boolean isLetter(byte c) {
            return c >= 'A' && c <= 'Z' || c >= 'a' && c <= 'z' || c >= '0' && c <= '9'
                || (url ? c == '-' || c == '_' : c == '+' || c == '/');
        }
    }
}
