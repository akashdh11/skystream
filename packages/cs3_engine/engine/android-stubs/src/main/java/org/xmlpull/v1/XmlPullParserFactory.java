package org.xmlpull.v1;

import dev.akash.cs3engine.stubs.StreamPullParser;
import java.util.HashMap;

/** Makes the XmlPull parsers extensions read a site's XML with (public domain API), over Java's own reader. */
public class XmlPullParserFactory {
    public static final String PROPERTY_NAME = "org.xmlpull.v1.XmlPullParserFactory";

    protected HashMap<String, Boolean> features = new HashMap<>();

    protected XmlPullParserFactory() {}

    public static XmlPullParserFactory newInstance() throws XmlPullParserException {
        return new XmlPullParserFactory();
    }

    public static XmlPullParserFactory newInstance(String unused, Class<?> unused2) throws XmlPullParserException {
        return newInstance();
    }

    public void setFeature(String name, boolean state) throws XmlPullParserException { features.put(name, state); }
    public boolean getFeature(String name) { return Boolean.TRUE.equals(features.get(name)); }
    public void setNamespaceAware(boolean awareness) { features.put(XmlPullParser.FEATURE_PROCESS_NAMESPACES, awareness); }
    public boolean isNamespaceAware() { return getFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES); }
    public void setValidating(boolean validating) { features.put(XmlPullParser.FEATURE_VALIDATION, validating); }
    public boolean isValidating() { return getFeature(XmlPullParser.FEATURE_VALIDATION); }

    public XmlPullParser newPullParser() throws XmlPullParserException {
        XmlPullParser parser = new StreamPullParser();
        for (String name : features.keySet()) {
            if (getFeature(name)) parser.setFeature(name, true);
        }
        return parser;
    }
}
