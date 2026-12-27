// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, changed.
package dalvik.system;

/** Android's loader of installed DEX files: see {@link BaseDexClassLoader}. */
public class PathClassLoader extends BaseDexClassLoader {
    public PathClassLoader(String dexPath, ClassLoader parent) {
        super(dexPath, null, null, parent);
    }

    public PathClassLoader(String dexPath, String librarySearchPath, ClassLoader parent) {
        super(dexPath, null, librarySearchPath, parent);
    }
}
