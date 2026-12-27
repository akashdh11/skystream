package androidx.media3.exoplayer.rtsp;

import android.net.Uri;
import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.ParserException;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.datasource.DataSpec;
import androidx.media3.datasource.TransferListener;
import androidx.media3.exoplayer.source.MediaSource;
import java.io.IOException;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;
import javax.net.SocketFactory;

/**
 * What the engine needs of Media3's RTSP, and what Media3 keeps to its own package: a session over UDP that
 * reads only while there is room, and its readers, to try an answer before Media3 gets it. Media3 reads
 * answers in a message of the playback thread, where an exception ends the whole app.
 *
 * <p>Only this file has to be here. All that uses it is in {@code dev.akash.skyplayer.net}.
 */
@UnstableApi
public final class SkyRtsp {
  /** How long a thread that waits for a packet may take to see that nobody wants it any more. */
  private static final int LOOK_MS = 200;

  /** Who may read when, over UDP. */
  public interface Reader {
    /** Waits until there is room for more. */
    void beforePacket() throws IOException;

    /** Nothing has come for a moment. It throws when that lasts too long, or when nobody wants more. */
    void onNothing() throws IOException;

    void onPacket(int bytes);
  }

  private SkyRtsp() {}

  /**
   * Media3's source. All that goes wrong with it is told by the {@code sockets} and the {@code reader}: it
   * would take a server that falls silent for the end, and only try TCP after eight seconds.
   *
   * @param reader gives who reads the packets of the session that begins. Without one they come over its own line,
   *     and not over UDP.
   */
  @NonNull
  public static MediaSource newSource(
      @NonNull MediaItem item,
      @Nullable Supplier<Reader> reader,
      @NonNull String userAgent,
      @NonNull SocketFactory sockets) {
    RtpDataChannel.Factory channels =
        reader == null
            ? new TransferRtpDataChannelFactory(/* timeoutMs= */ Integer.MAX_VALUE)
            : new Channels(reader);
    return new RtspMediaSource(item, channels, userAgent, sockets, /* debugLoggingEnabled= */ false);
  }

  /**
   * Whether Media3 can read the {@code description} of a source, and has a reader for something in it.
   */
  public static boolean canRead(
      @NonNull List<String> headers, @NonNull String description, @NonNull Uri uri) {
    try {
      boolean hasTrack = false;
      RtspHeaders all = new RtspHeaders.Builder().addAll(headers).build();
      for (MediaDescription media :
          SessionDescriptionParser.parse(description).mediaDescriptionList) {
        if (RtpPayloadFormat.isFormatSupported(media)) {
          new RtspMediaTrack(all, media, uri);
          hasTrack = true;
        }
      }
      return hasTrack;
    } catch (ParserException | RuntimeException e) {
      return false;
    }
  }

  /**
   * Whether a {@code Range} has an end: a channel's doesn't, or it lies at its start. Null when
   * Media3 can't read it.
   */
  @Nullable
  public static Boolean hasEnd(@NonNull String range) {
    try {
      RtspSessionTiming timing = RtspSessionTiming.parseTiming(range);
      return !timing.isLive() && timing.getDurationMs() > 0;
    } catch (ParserException | RuntimeException e) {
      return null;
    }
  }

  /** Whether Media3 can read an {@code RTP-Info}, the header that says where in time each track begins. */
  public static boolean canReadTimes(@NonNull String info, @NonNull Uri uri) {
    try {
      for (RtspTrackTiming timing : RtspTrackTiming.parseTrackTiming(info, uri)) {
        if (timing.uri.getPath() == null) {
          return false;
        }
      }
      return true;
    } catch (ParserException | RuntimeException e) {
      return false;
    }
  }

  /** Media3's own, but each asks before it reads. */
  private static final class Channels implements RtpDataChannel.Factory {
    private final RtpDataChannel.Factory media3 = new UdpDataSourceRtpDataChannelFactory(LOOK_MS);
    private final Supplier<Reader> reader;

    Channels(Supplier<Reader> reader) {
      this.reader = reader;
    }

    @Override
    public RtpDataChannel createAndOpenDataChannel(int trackId) throws IOException {
      return new Channel(media3.createAndOpenDataChannel(trackId), reader.get());
    }
  }

  private static final class Channel implements RtpDataChannel {
    private final RtpDataChannel media3;
    private final Reader reader;

    Channel(RtpDataChannel media3, Reader reader) {
      this.media3 = media3;
      this.reader = reader;
    }

    @Override
    public int read(byte[] buffer, int offset, int length) throws IOException {
      reader.beforePacket();
      while (true) {
        int count = media3.read(buffer, offset, length);
        if (count != C.RESULT_END_OF_INPUT) {
          reader.onPacket(count);
          return count;
        }
        reader.onNothing();
      }
    }

    @Override
    public String getTransport() {
      return media3.getTransport();
    }

    @Override
    public int getLocalPort() {
      return media3.getLocalPort();
    }

    @Override
    public boolean needsClosingOnLoadCompletion() {
      return media3.needsClosingOnLoadCompletion();
    }

    @Nullable
    @Override
    public RtspMessageChannel.InterleavedBinaryDataListener getInterleavedBinaryDataListener() {
      return media3.getInterleavedBinaryDataListener();
    }

    @Override
    public void addTransferListener(TransferListener transferListener) {
      media3.addTransferListener(transferListener);
    }

    @Override
    public long open(DataSpec dataSpec) throws IOException {
      return media3.open(dataSpec);
    }

    @Nullable
    @Override
    public Uri getUri() {
      return media3.getUri();
    }

    @Override
    public Map<String, List<String>> getResponseHeaders() {
      return media3.getResponseHeaders();
    }

    @Override
    public void close() throws IOException {
      media3.close();
    }
  }
}
