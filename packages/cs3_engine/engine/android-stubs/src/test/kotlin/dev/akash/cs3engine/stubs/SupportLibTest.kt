package dev.akash.cs3engine.stubs

import android.webkit.WebView
import java.lang.reflect.InvocationHandler
import kotlin.test.Test
import kotlin.test.assertEquals

class SupportLibTest {
    private interface FeaturesOnly {
        fun getSupportedFeatures(): Array<String>
    }

    @Test
    fun `the web view's support library is there, as androidx looks for it, and has no features`() {
        val glue = Class.forName("org.chromium.support_lib_glue.SupportLibReflectionUtil", false, WebView.getWebViewClassLoader())
        val factory = glue.getDeclaredMethod("createWebViewProviderFactory").invoke(null) as InvocationHandler
        val features = factory.invoke(null, FeaturesOnly::class.java.getMethod("getSupportedFeatures"), null) as Array<*>
        assertEquals(0, features.size)
    }
}
