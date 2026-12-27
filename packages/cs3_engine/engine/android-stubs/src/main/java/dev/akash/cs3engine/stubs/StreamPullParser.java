package dev.akash.cs3engine.stubs;

import java.io.IOException;
import java.io.InputStream;
import java.io.Reader;
import java.util.Objects;
import javax.xml.namespace.QName;
import javax.xml.stream.XMLInputFactory;
import javax.xml.stream.XMLStreamConstants;
import javax.xml.stream.XMLStreamException;
import javax.xml.stream.XMLStreamReader;
import org.xmlpull.v1.XmlPullParser;
import org.xmlpull.v1.XmlPullParserException;

/**
 * Android's {@code XmlPullParser} over Java's own streaming reader, for extensions that read a site's XML (a feed, a
 * map of its pages) themselves. As Android's: {@link #next} joins the pieces of a text over what stands between them, a
 * document's type is passed over, and nothing outside the document is fetched. An empty tag isn't told from a start
 * and an end, which Java's reader doesn't say.
 */
public final class StreamPullParser implements XmlPullParser {
    private boolean namespaces;
    private XMLStreamReader in;

    /** What {@link #in} is made from as the first event is asked for: nothing is read before that. */
    private Opening opening;
    private String encoding;
    private int type = START_DOCUMENT;
    private int depth;
    private String text;

    /** Whether the reader stands on an event {@link #next} has read already, behind a text. */
    private boolean ahead;

    @Override
    public void setFeature(String name, boolean state) throws XmlPullParserException {
        if (FEATURE_PROCESS_NAMESPACES.equals(name)) {
            if (opening != null) throw new XmlPullParserException("namespaces are set before the input");
            namespaces = state;
        } else if (state && FEATURE_VALIDATION.equals(name)) {
            throw new XmlPullParserException("unsupported feature: " + name);
        }
    }

    @Override public boolean getFeature(String name) { return FEATURE_PROCESS_NAMESPACES.equals(name) && namespaces; }
    @Override public void setProperty(String name, Object value) throws XmlPullParserException { throw new XmlPullParserException("unsupported property: " + name); }
    @Override public Object getProperty(String name) { return null; }

    @Override
    public void setInput(Reader reader) {
        begin(null, reader == null ? null : factory -> factory.createXMLStreamReader(reader));
    }

    @Override
    public void setInput(InputStream stream, String inputEncoding) {
        if (stream == null) throw new IllegalArgumentException("inputStream == null");
        begin(inputEncoding, factory -> inputEncoding == null ? factory.createXMLStreamReader(stream) : factory.createXMLStreamReader(stream, inputEncoding));
    }

    private void begin(String inputEncoding, Opening input) {
        in = null;
        opening = input;
        encoding = inputEncoding;
        type = START_DOCUMENT;
        depth = 0;
        text = null;
        ahead = false;
    }

    private interface Opening {
        XMLStreamReader on(XMLInputFactory factory) throws XMLStreamException;
    }

    private XMLStreamReader open() throws XMLStreamException {
        // Java's own, whatever an extension's jars bring.
        XMLInputFactory factory = XMLInputFactory.newDefaultFactory();
        factory.setProperty(XMLInputFactory.IS_NAMESPACE_AWARE, namespaces);
        factory.setProperty(XMLInputFactory.IS_COALESCING, true);
        factory.setProperty(XMLInputFactory.SUPPORT_DTD, false);
        factory.setProperty(XMLInputFactory.IS_SUPPORTING_EXTERNAL_ENTITIES, false);
        return opening.on(factory);
    }

    @Override
    public int next() throws XmlPullParserException, IOException {
        StringBuilder joined = null;
        while (true) {
            int event = step();
            switch (event) {
                case TEXT:
                case IGNORABLE_WHITESPACE:
                case ENTITY_REF:
                    // Nothing outside the root is a text.
                    if (depth == 0) continue;
                    joined = (joined == null ? new StringBuilder() : joined).append(text);
                    continue;
                case COMMENT:
                case PROCESSING_INSTRUCTION:
                case DOCDECL:
                    continue;
                default:
                    if (joined == null || joined.length() == 0) return type = arrived(event);
                    ahead = true;
                    text = joined.toString();
                    return type = TEXT;
            }
        }
    }

    @Override
    public int nextToken() throws XmlPullParserException, IOException {
        return type = arrived(step());
    }

    /** The reader's next event, as this API's; its text is in {@link #text}. A tag counts once it has {@link #arrived}. */
    private int step() throws XmlPullParserException, IOException {
        if (opening == null) throw new XmlPullParserException("no input", this, null);
        // An end tag is left behind now.
        if (type == END_TAG) {
            depth--;
            type = TEXT;
        }
        try {
            int event;
            if (in == null) in = open();
            if (ahead) {
                ahead = false;
                event = in.getEventType();
            } else {
                event = in.hasNext() ? in.next() : XMLStreamConstants.END_DOCUMENT;
            }
            text = null;
            switch (event) {
                case XMLStreamConstants.START_ELEMENT: return START_TAG;
                case XMLStreamConstants.END_ELEMENT: return END_TAG;
                case XMLStreamConstants.END_DOCUMENT: return END_DOCUMENT;
                case XMLStreamConstants.COMMENT: text = in.getText(); return COMMENT;
                case XMLStreamConstants.PROCESSING_INSTRUCTION:
                    text = in.getPITarget() + (in.getPIData() == null ? "" : " " + in.getPIData());
                    return PROCESSING_INSTRUCTION;
                case XMLStreamConstants.DTD: return DOCDECL;
                case XMLStreamConstants.SPACE: text = in.getText(); return IGNORABLE_WHITESPACE;
                case XMLStreamConstants.ENTITY_REFERENCE: text = Objects.toString(in.getText(), ""); return ENTITY_REF;
                default: text = in.getText(); return TEXT;
            }
        } catch (XMLStreamException e) {
            if (e.getNestedException() instanceof IOException) throw (IOException) e.getNestedException();
            throw new XmlPullParserException("the document is broken", this, e);
        }
    }

    private int arrived(int event) {
        if (event == START_TAG) depth++;
        return event;
    }

    @Override public int getEventType() { return type; }
    @Override public int getDepth() { return depth; }
    @Override public String getInputEncoding() { return encoding != null || in == null ? encoding : in.getEncoding(); }
    @Override public void defineEntityReplacementText(String entityName, String replacementText) {}

    private boolean isTag() { return type == START_TAG || type == END_TAG; }

    @Override public String getName() { return isTag() ? in.getLocalName() : null; }
    @Override public String getPrefix() { return isTag() && namespaces ? emptyIsNull(in.getPrefix()) : null; }
    @Override public String getNamespace() { return isTag() ? orEmpty(namespaces ? in.getNamespaceURI() : null) : null; }
    @Override public String getNamespace(String prefix) { return in == null ? null : in.getNamespaceURI(prefix == null ? "" : prefix); }
    @Override public int getNamespaceCount(int depth) { return isTag() && namespaces && depth == this.depth ? in.getNamespaceCount() : 0; }
    @Override public String getNamespacePrefix(int pos) { return emptyIsNull(in.getNamespacePrefix(pos)); }
    @Override public String getNamespaceUri(int pos) { return in.getNamespaceURI(pos); }

    @Override public String getText() { return text; }

    @Override
    public char[] getTextCharacters(int[] holderForStartAndLength) {
        holderForStartAndLength[0] = text == null ? -1 : 0;
        holderForStartAndLength[1] = text == null ? -1 : text.length();
        return text == null ? null : text.toCharArray();
    }

    @Override
    public boolean isWhitespace() throws XmlPullParserException {
        if (type != TEXT && type != IGNORABLE_WHITESPACE && type != CDSECT) throw new XmlPullParserException("not a text", this, null);
        return text.isBlank();
    }

    @Override public boolean isEmptyElementTag() { return false; }

    @Override public int getAttributeCount() { return type == START_TAG ? in.getAttributeCount() : -1; }
    @Override public String getAttributeNamespace(int index) { return orEmpty(namespaces ? in.getAttributeNamespace(at(index)) : null); }
    /** Whole, prefix and all, where no namespaces were asked for. Java's reader takes it apart there too. */
    @Override
    public String getAttributeName(int index) {
        QName name = in.getAttributeName(at(index));
        return namespaces || name.getPrefix().isEmpty() ? name.getLocalPart() : name.getPrefix() + ":" + name.getLocalPart();
    }

    @Override public String getAttributePrefix(int index) { return namespaces ? emptyIsNull(in.getAttributePrefix(at(index))) : null; }
    @Override public String getAttributeType(int index) { return "CDATA"; }
    @Override public boolean isAttributeDefault(int index) { return false; }
    @Override public String getAttributeValue(int index) { return in.getAttributeValue(at(index)); }

    @Override
    public String getAttributeValue(String namespace, String name) {
        for (int i = 0; i < getAttributeCount(); i++) {
            if (getAttributeName(i).equals(name) && (namespace == null || getAttributeNamespace(i).equals(namespace))) return getAttributeValue(i);
        }
        return null;
    }

    private int at(int index) {
        if (index < 0 || index >= getAttributeCount()) throw new IndexOutOfBoundsException("attribute " + index);
        return index;
    }

    @Override
    public void require(int type, String namespace, String name) throws XmlPullParserException {
        if (type != this.type || namespace != null && !namespace.equals(getNamespace()) || name != null && !name.equals(getName())) {
            throw new XmlPullParserException("expected: " + TYPES[type] + (name == null ? "" : " " + name), this, null);
        }
    }

    @Override
    public String nextText() throws XmlPullParserException, IOException {
        if (type != START_TAG) throw new XmlPullParserException("precondition: START_TAG", this, null);
        if (next() == END_TAG) return "";
        if (type != TEXT) throw new XmlPullParserException("a tag stands in the text", this, null);
        String found = text;
        if (next() != END_TAG) throw new XmlPullParserException("END_TAG expected", this, null);
        return found;
    }

    @Override
    public int nextTag() throws XmlPullParserException, IOException {
        next();
        if (type == TEXT && isWhitespace()) next();
        if (!isTag()) throw new XmlPullParserException("unexpected type", this, null);
        return type;
    }

    @Override public int getLineNumber() { return in == null ? -1 : in.getLocation().getLineNumber(); }
    @Override public int getColumnNumber() { return in == null ? -1 : in.getLocation().getColumnNumber(); }

    /** Where it stands; never what stands there. */
    @Override public String getPositionDescription() { return TYPES[type] + "@" + getLineNumber() + ":" + getColumnNumber(); }

    private static String orEmpty(String text) { return text == null ? NO_NAMESPACE : text; }
    private static String emptyIsNull(String text) { return text == null || text.isEmpty() ? null : text; }
}
