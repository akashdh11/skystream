package dev.akash.skystream

import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Keeps an Android TV's layout [TARGET_WIDTH_DP] dp wide, whatever density the box reports.
 *
 * Boxes report their own density: a 1080p panel is 960 dp wide at 320 dpi and 1920 dp wide at
 * 160 dpi, a 4K panel 960 dp at 640 dpi and 3840 dp at 160 dpi. The app is built for 960 dp, and
 * TV uses native dp with no app-wide scaling, so [normalise] hands the activity a context at the
 * density that makes the panel 960 dp wide. Flutter takes its pixel ratio from the activity's
 * resources.
 */
object TvDensity {
    /** The width, in dp, an Android TV is laid out at. */
    const val TARGET_WIDTH_DP = 960

    /** How far from [TARGET_WIDTH_DP] a screen may be and still keep the density it reports. */
    const val TOLERANCE_DP = 8

    /**
     * The density to run at, or null when the reported one stays: not a television, or a screen
     * already [TARGET_WIDTH_DP] dp wide, give or take [TOLERANCE_DP].
     *
     * The long side is the width, so a box that reports its panel in portrait is read as it is
     * laid out. A television at 1280 x 720 and 213 dpi (tvdpi) is 961.5 dp wide and is left
     * alone, which is why the tolerance exists.
     */
    fun targetDensityDpi(isTv: Boolean, widthPx: Int, heightPx: Int, densityDpi: Int): Int? {
        val longSide = max(widthPx, heightPx)
        if (!isTv || longSide <= 0 || densityDpi <= 0) return null
        val widthDp = longSide * 160.0 / densityDpi
        if (abs(widthDp - TARGET_WIDTH_DP) <= TOLERANCE_DP) return null
        return (longSide * 160.0 / TARGET_WIDTH_DP).roundToInt()
    }

    /**
     * Whether this is an Android TV: the leanback feature a certified one declares, or the older
     * television feature, the only one an uncertified AOSP box on a television declares. The
     * Dart side decides the same way (`lib/core/providers/device_info_provider.dart`).
     */
    @Suppress("DEPRECATION")
    fun isTelevision(context: Context): Boolean {
        val packages = context.packageManager
        return packages.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
            packages.hasSystemFeature(PackageManager.FEATURE_TELEVISION)
    }

    /**
     * [base] itself, or, when [targetDensityDpi] asks for another density, a context over the
     * same screen that runs at it.
     *
     * The override holds the density and the three sizes in dp that go with it (width, height and
     * the smaller of the two), and nothing else. So what the system changes later, such as night
     * mode, the locale or the screen's size in pixels, still reaches the context's resources, and
     * the override stays through those changes. The density and the sizes in dp stay as set: a
     * screen that changes size or density mid-session is laid out at its new size in pixels but at
     * the old density, until the next launch makes the context again.
     */
    fun normalise(base: Context): Context {
        val metrics = base.resources.displayMetrics
        val target = targetDensityDpi(
            isTelevision(base),
            metrics.widthPixels,
            metrics.heightPixels,
            base.resources.configuration.densityDpi,
        ) ?: return base
        val widthDp = metrics.widthPixels * 160 / target
        val heightDp = metrics.heightPixels * 160 / target
        val overrideConfig = Configuration().apply {
            densityDpi = target
            screenWidthDp = widthDp
            screenHeightDp = heightDp
            smallestScreenWidthDp = min(widthDp, heightDp)
        }
        return base.createConfigurationContext(overrideConfig)
    }
}
