package android.util;

import dev.akash.cs3engine.stubs.StreamPullParser;
import org.xmlpull.v1.XmlPullParser;
import org.xmlpull.v1.XmlPullParserException;

/** Android's maker of XmlPull parsers: they know namespaces from the start. */
public class Xml {
    private Xml() {}

    public static String FEATURE_RELAXED = "http://xmlpull.org/v1/doc/features.html#relaxed";

    public static XmlPullParser newPullParser() {
        StreamPullParser parser = new StreamPullParser();
        try {
            parser.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, true);
        } catch (XmlPullParserException e) {
            throw new AssertionError(e);
        }
        return parser;
    }
}
