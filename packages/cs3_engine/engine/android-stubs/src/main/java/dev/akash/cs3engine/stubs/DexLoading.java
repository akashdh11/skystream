// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, changed.
package dev.akash.cs3engine.stubs;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.List;
import java.util.zip.ZipEntry;
import java.util.zip.ZipOutputStream;

/**
 * Code an extension loads itself, through dalvik.system's class loaders: an extension that carries others inside it.
 * The engine turns it into JVM classes as it does an extension's own code, with the same calls sent to its stand-ins;
 * JvmPluginLoader says how. Without it, as in a test of the stand-ins alone, there is nothing such a loader can load.
 */
public final class DexLoading {
    public interface Loader {
        /**
         * One class loader over all of {@code dex}, zips that hold DEX code (.cs3, .jar, .apk): their classes know each
         * other. Under {@code parent}, which may be null.
         */
        ClassLoader load(List<File> dex, ClassLoader parent) throws Exception;

        /** Where code that came as no such zip is kept, by its contents, so that its conversion is found again. */
        File folder();
    }

    private static volatile Loader loader;

    private DexLoading() {}

    public static void install(Loader value) {
        loader = value;
    }

    /** A class loader over the code in {@code files}, DEX files or zips that hold some, under {@code parent}. */
    public static ClassLoader load(List<File> files, ClassLoader parent) {
        try {
            List<File> zips = new ArrayList<>();
            for (File file : files) {
                zips.add(isZip(file) ? file : kept(new byte[][] {Files.readAllBytes(file.toPath())}));
            }
            return installed().load(zips, parent);
        } catch (Exception e) {
            // Neither its path nor its words: they are the extension's.
            throw new IllegalStateException("An extension's own code could not be loaded: " + e.getClass().getSimpleName(), e);
        }
    }

    /** A class loader over {@code dex}, the contents of DEX files that belong together, under {@code parent}. */
    public static ClassLoader load(byte[][] dex, ClassLoader parent) {
        try {
            return installed().load(List.of(kept(dex)), parent);
        } catch (Exception e) {
            throw new IllegalStateException("An extension's own code could not be loaded: " + e.getClass().getSimpleName(), e);
        }
    }

    private static Loader installed() {
        Loader installed = loader;
        if (installed == null) throw new UnsupportedOperationException("Nothing loads DEX code here");
        return installed;
    }

    /** {@code dex} as a zip in {@link Loader#folder}, named by its contents; one that is there already is marked as used. */
    private static File kept(byte[][] dex) throws IOException, GeneralSecurityException {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        for (byte[] code : dex) {
            if (!isDex(code)) throw new IOException("no DEX code");
            digest.update(code);
        }
        StringBuilder name = new StringBuilder();
        for (byte b : digest.digest()) name.append(String.format("%02x", b));
        File folder = installed().folder();
        File file = new File(folder, name + ".zip");
        if (file.isFile()) {
            file.setLastModified(System.currentTimeMillis());
            return file;
        }
        if (!folder.isDirectory() && !folder.mkdirs() && !folder.isDirectory()) throw new IOException("no folder for it");
        // Built aside and moved into place, so that it is either whole or absent.
        File building = File.createTempFile(name.substring(0, 16), ".tmp", folder);
        try {
            try (ZipOutputStream out = new ZipOutputStream(new FileOutputStream(building))) {
                for (int i = 0; i < dex.length; i++) {
                    // As in an app: classes.dex, classes2.dex, ...
                    out.putNextEntry(new ZipEntry(i == 0 ? "classes.dex" : "classes" + (i + 1) + ".dex"));
                    out.write(dex[i]);
                    out.closeEntry();
                }
            }
            if (!building.renameTo(file) && !file.isFile()) throw new IOException("it could not be kept");
        } finally {
            building.delete();
        }
        return file;
    }

    private static boolean isDex(byte[] code) {
        return code.length > 4 && code[0] == 'd' && code[1] == 'e' && code[2] == 'x' && code[3] == '\n';
    }

    private static boolean isZip(File file) throws IOException {
        try (InputStream in = new FileInputStream(file)) {
            return in.read() == 'P' && in.read() == 'K';
        }
    }
}
