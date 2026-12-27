package androidx.media3.exoplayer.hls;

import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.source.SequenceableLoader;
import java.io.IOException;

/**
 * What the engine needs of Media3's HLS, and what Media3 keeps to its own package: to have one of a stream's loaders go to
 * another place without the others.
 *
 * <p>Media3 itself does that for all of them, and then has it learned anew how the times of the segments lie to the film's.
 * All loaders share that, so whoever goes alone must not: what it loads next has to lie as what the others go on with.
 *
 * <p>Only this file has to be here. All that uses it is in {@code dev.akash.skyplayer.net}.
 */
@UnstableApi
public final class SkyHls {
  private SkyHls() {}

  /** Whether that is a loader of an HLS stream. The other methods are for these alone. */
  public static boolean isLoader(SequenceableLoader loader) {
    return loader instanceof HlsSampleStreamWrapper;
  }

  /** Has it forget all it has, a fatal error too, and load from there on. */
  public static void goTo(SequenceableLoader loader, long positionUs) {
    ((HlsSampleStreamWrapper) loader).seekToUs(positionUs, /* forceReset= */ true);
  }

  /** Throws what has ended its loading, if anything has. */
  public static void maybeThrowError(SequenceableLoader loader) throws IOException {
    ((HlsSampleStreamWrapper) loader).maybeThrowError();
  }
}
