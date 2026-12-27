package dev.akash.skystream

import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

class TvDensityTest {
    @Test fun aBoxAt160DpiIsNormalisedTo960Dp() = assertEquals(320, TvDensity.targetDensityDpi(true, 1920, 1080, 160))
    @Test fun aStandard1080pTvIsLeftAlone() = assertNull(TvDensity.targetDensityDpi(true, 1920, 1080, 320))
    @Test fun a720pTvAtTvdpiIsWithinTolerance() = assertNull(TvDensity.targetDensityDpi(true, 1280, 720, 213))
    @Test fun a4kInterfaceAt640IsLeftAlone() = assertNull(TvDensity.targetDensityDpi(true, 3840, 2160, 640))
    @Test fun a4kInterfaceAt320IsNormalised() = assertEquals(640, TvDensity.targetDensityDpi(true, 3840, 2160, 320))
    @Test fun aCheap1024x600Box() = assertEquals(171, TvDensity.targetDensityDpi(true, 1024, 600, 160))
    @Test fun aBoxReportingPortraitUsesItsLongSide() = assertEquals(320, TvDensity.targetDensityDpi(true, 1080, 1920, 160))
    @Test fun eightDpBesideTheTargetIsWithinTolerance() {
        assertNull(TvDensity.targetDensityDpi(true, 968, 544, 160))
        assertNull(TvDensity.targetDensityDpi(true, 952, 536, 160))
    }
    @Test fun nineDpBesideTheTargetIsNormalised() {
        assertEquals(162, TvDensity.targetDensityDpi(true, 969, 545, 160))
        assertEquals(159, TvDensity.targetDensityDpi(true, 951, 535, 160))
    }
    @Test fun aScreenWithoutASizeOrADensityIsLeftAlone() {
        assertNull(TvDensity.targetDensityDpi(true, 0, 0, 160))
        assertNull(TvDensity.targetDensityDpi(true, 1920, 1080, 0))
    }
    @Test fun phonesAndTabletsAreNeverTouched() = assertNull(TvDensity.targetDensityDpi(false, 1920, 1080, 160))
}

@RunWith(RobolectricTestRunner::class)
class TvDensityContextTest {
    private val app: Context get() = RuntimeEnvironment.getApplication()

    @Test @Config(qualifiers = "w1920dp-h1080dp-land-mdpi")
    fun aTelevisionContextIs960DpAt320Dpi() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        val ctx = TvDensity.normalise(app)
        assertEquals(320, ctx.resources.displayMetrics.densityDpi)
        assertEquals(960, ctx.resources.configuration.screenWidthDp)
        // The height and the smallest width, which resource selection reads, follow the density too.
        assertEquals(540, ctx.resources.configuration.screenHeightDp)
        assertEquals(540, ctx.resources.configuration.smallestScreenWidthDp)
    }

    // A box that reports its panel upright: the long side is 960 dp all the same.
    @Test @Config(qualifiers = "w1080dp-h1920dp-port-mdpi")
    fun anUprightTelevisionContextIs960DpHighAt320Dpi() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        val ctx = TvDensity.normalise(app)
        assertEquals(320, ctx.resources.displayMetrics.densityDpi)
        assertEquals(540, ctx.resources.configuration.screenWidthDp)
        assertEquals(960, ctx.resources.configuration.screenHeightDp)
        assertEquals(540, ctx.resources.configuration.smallestScreenWidthDp)
    }

    // What a box without Google's leave says of itself.
    @Suppress("DEPRECATION")
    @Test @Config(qualifiers = "w1920dp-h1080dp-land-mdpi")
    fun aTelevisionByTheOlderFeatureAloneIsNormalisedToo() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_TELEVISION, true)
        assertEquals(320, TvDensity.normalise(app).resources.displayMetrics.densityDpi)
    }

    @Test @Config(qualifiers = "w960dp-h540dp-land-xhdpi") // 1920 × 1080 px at 320 dpi
    fun aStandardTelevisionContextIsReturnedUnchanged() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        assertSame(app, TvDensity.normalise(app))
    }

    @Test @Config(qualifiers = "w1920dp-h1080dp-land-mdpi")
    fun aContextThatIsNotATelevisionIsReturnedUnchanged() = assertSame(app, TvDensity.normalise(app))

    // The override holds the density and the sizes in dp and nothing else, so what the system
    // changes later (night mode here) still reaches the context while the density stays.
    @Test @Config(qualifiers = "w1920dp-h1080dp-land-mdpi")
    fun aNightModeChangeStillReachesTheContextAndItsDensityStays() {
        shadowOf(app.packageManager).setSystemFeature(PackageManager.FEATURE_LEANBACK, true)
        val ctx = TvDensity.normalise(app)
        RuntimeEnvironment.setQualifiers("+night")
        assertEquals(Configuration.UI_MODE_NIGHT_YES, ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK)
        assertEquals(320, ctx.resources.displayMetrics.densityDpi)
        assertEquals(960, ctx.resources.configuration.screenWidthDp)
    }
}
