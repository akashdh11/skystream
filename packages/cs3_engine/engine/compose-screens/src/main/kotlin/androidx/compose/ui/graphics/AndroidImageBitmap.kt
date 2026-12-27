@file:JvmName("AndroidImageBitmap_androidKt")

package androidx.compose.ui.graphics

import android.graphics.Bitmap
import androidx.compose.ui.graphics.colorspace.ColorSpace
import androidx.compose.ui.graphics.colorspace.ColorSpaces

/** A picture, only so that it can be handed on: the app draws a page's words and controls, not its pictures. */
private class HeldBitmap(private val bitmap: Bitmap) : ImageBitmap {
    override val width: Int get() = bitmap.width
    override val height: Int get() = bitmap.height
    override val colorSpace: ColorSpace get() = ColorSpaces.Srgb
    override val hasAlpha: Boolean get() = true
    override val config: ImageBitmapConfig get() = ImageBitmapConfig.Argb8888

    override fun readPixels(buffer: IntArray, startX: Int, startY: Int, width: Int, height: Int, bufferOffset: Int, stride: Int) {}
    override fun prepareToDraw() {}
}

fun Bitmap.asImageBitmap(): ImageBitmap = HeldBitmap(this)
