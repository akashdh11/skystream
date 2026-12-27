package androidx.compose.material3

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf

private val LocalTypography = staticCompositionLocalOf { Typography() }

class Shapes internal constructor()

object MaterialTheme {
    val typography: Typography
        @Composable @ReadOnlyComposable get() = LocalTypography.current
}

/** A page's colours and shapes are the app's; its type scale says what is a heading. */
@Composable
fun MaterialTheme(
    colorScheme: ColorScheme = ColorScheme.Any,
    shapes: Shapes = Shapes(),
    typography: Typography = MaterialTheme.typography,
    content: @Composable () -> Unit,
) = CompositionLocalProvider(LocalTypography provides typography) { ProvideTextStyle(typography.bodyLarge, content) }
