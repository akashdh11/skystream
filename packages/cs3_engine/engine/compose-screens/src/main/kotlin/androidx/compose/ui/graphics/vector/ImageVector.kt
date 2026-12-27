package androidx.compose.ui.graphics.vector

import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.unit.Dp

/** A drawn icon: its name is all that is kept of it. */
class ImageVector internal constructor(val name: String) {
    class Builder(
        private val name: String = "",
        defaultWidth: Dp,
        defaultHeight: Dp,
        viewportWidth: Float,
        viewportHeight: Float,
        tintColor: Color = Color.Unspecified,
        tintBlendMode: BlendMode = BlendMode.SrcIn,
        autoMirror: Boolean = false,
    ) {
        fun addPath(
            pathData: List<PathNode>,
            pathFillType: PathFillType = PathFillType.NonZero,
            name: String = "",
            fill: Brush? = null,
            fillAlpha: Float = 1f,
            stroke: Brush? = null,
            strokeAlpha: Float = 1f,
            strokeLineWidth: Float = 0f,
            strokeLineCap: StrokeCap = StrokeCap.Butt,
            strokeLineJoin: StrokeJoin = StrokeJoin.Miter,
            strokeLineMiter: Float = 4f,
            trimPathStart: Float = 0f,
            trimPathEnd: Float = 1f,
            trimPathOffset: Float = 0f,
        ): Builder = this

        fun build(): ImageVector = ImageVector(name)
    }
}
