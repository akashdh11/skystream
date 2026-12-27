// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, changed.
package dalvik.system;

import java.io.File;

/** Android's loader of DEX files: see {@link BaseDexClassLoader}. */
public class DexClassLoader extends BaseDexClassLoader {
    public DexClassLoader(String dexPath, String optimizedDirectory, String librarySearchPath, ClassLoader parent) {
        super(dexPath, optimizedDirectory == null ? null : new File(optimizedDirectory), librarySearchPath, parent);
    }
}
