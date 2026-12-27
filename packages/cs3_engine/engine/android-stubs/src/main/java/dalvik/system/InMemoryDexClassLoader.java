// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, changed.
package dalvik.system;

import java.nio.ByteBuffer;

/** Android's loader of DEX code given in memory: see {@link BaseDexClassLoader}. */
public final class InMemoryDexClassLoader extends BaseDexClassLoader {
    public InMemoryDexClassLoader(ByteBuffer[] dexBuffers, String librarySearchPath, ClassLoader parent) {
        super(dexBuffers, librarySearchPath, parent);
    }

    public InMemoryDexClassLoader(ByteBuffer[] dexBuffers, ClassLoader parent) {
        super(dexBuffers, null, parent);
    }

    public InMemoryDexClassLoader(ByteBuffer dexBuffer, ClassLoader parent) {
        super(new ByteBuffer[] {dexBuffer}, null, parent);
    }
}
