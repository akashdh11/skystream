package dev.akash.cs3engine.stubs;

/**
 * What the engine's class loader marks its placeholders with: the empty classes it makes for Android and
 * CloudStream app classes it lacks, so extension classes that merely mention one still load.
 */
public interface Placeholder {
    /** Whether {@code type} is such a class itself, and not an extension's own that extends one. */
    static boolean isMadeUp(Class<?> type) {
        for (Class<?> marked : type.getInterfaces()) if (marked == Placeholder.class) return true;
        return false;
    }
}
