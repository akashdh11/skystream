// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, changed.
package dalvik.system;

import dev.akash.cs3engine.stubs.DexLoading;
import dev.akash.cs3engine.stubs.Placeholder;
import java.io.File;
import java.io.IOException;
import java.net.URL;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Enumeration;
import java.util.List;

/**
 * Android's loader of DEX code: here the engine converts it to JVM classes ({@link DexLoading}), all its files under one
 * loader. Its classes come first from the parent, as on Android, then from the files in their order.
 */
public class BaseDexClassLoader extends ClassLoader {
    /** Over the files, under the parent; null without any. */
    private final ClassLoader code;

    public BaseDexClassLoader(String dexPath, File optimizedDirectory, String librarySearchPath, ClassLoader parent) {
        super(parent);
        List<File> files = new ArrayList<>();
        for (String path : dexPath == null ? new String[0] : dexPath.split(File.pathSeparator)) {
            // As on Android, a file that isn't there has no classes, and is no error yet.
            File file = new File(path);
            if (!path.isEmpty() && file.isFile()) files.add(file);
        }
        code = files.isEmpty() ? null : DexLoading.load(files, parent);
    }

    public BaseDexClassLoader(ByteBuffer[] dexFiles, String librarySearchPath, ClassLoader parent) {
        super(parent);
        byte[][] files = new byte[dexFiles.length][];
        for (int i = 0; i < files.length; i++) {
            files[i] = new byte[dexFiles[i].remaining()];
            dexFiles[i].duplicate().get(files[i]);
        }
        code = files.length == 0 ? null : DexLoading.load(files, parent);
    }

    /** Asked for by name, a class that was only made up isn't there, as on Android: only code that mentions one gets it. */
    @Override
    protected Class<?> loadClass(String name, boolean resolve) throws ClassNotFoundException {
        Class<?> found = code == null ? super.loadClass(name, resolve) : code.loadClass(name);
        if (Placeholder.isMadeUp(found)) throw new ClassNotFoundException(name);
        return found;
    }

    @Override
    protected Class<?> findClass(String name) throws ClassNotFoundException {
        if (code == null) throw new ClassNotFoundException(name);
        return code.loadClass(name);
    }

    @Override
    protected URL findResource(String name) {
        return code == null ? null : code.getResource(name);
    }

    @Override
    protected Enumeration<URL> findResources(String name) throws IOException {
        return code == null ? Collections.emptyEnumeration() : code.getResources(name);
    }

    /** No native library loads here. */
    public String findLibrary(String name) {
        return null;
    }
}
