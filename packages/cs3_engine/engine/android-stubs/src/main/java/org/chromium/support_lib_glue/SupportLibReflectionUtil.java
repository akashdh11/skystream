// From Streamlah's engine-desktop (GPL-3.0), commit 24f3f89, with its words made ours.
package org.chromium.support_lib_glue;

import java.lang.reflect.InvocationHandler;

/**
 * Chromium's way in for androidx.webkit, and for the copies of it that extensions carry: its factory says which of the
 * support library's features the web view has. The stand-in web view has none, as an old Android's, so that the library
 * keeps to plain web view calls instead of failing on a missing provider.
 */
public final class SupportLibReflectionUtil {
    private SupportLibReflectionUtil() {}

    public static InvocationHandler createWebViewProviderFactory() {
        return (proxy, method, args) -> {
            switch (method.getName()) {
                case "getSupportedFeatures": return new String[0];
                case "hashCode": return System.identityHashCode(proxy);
                case "equals": return proxy == args[0];
                case "toString": return "No support library features";
                default: return null;
            }
        };
    }
}
