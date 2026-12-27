package androidx.compose.material3

import androidx.compose.ui.graphics.Color

/** A page's colours, which the app has its own for. */
class ColorScheme internal constructor() {
    internal companion object {
        val Any = ColorScheme()
    }
}

fun darkColorScheme(
    primary: Color = Color.Unspecified,
    onPrimary: Color = Color.Unspecified,
    primaryContainer: Color = Color.Unspecified,
    onPrimaryContainer: Color = Color.Unspecified,
    inversePrimary: Color = Color.Unspecified,
    secondary: Color = Color.Unspecified,
    onSecondary: Color = Color.Unspecified,
    secondaryContainer: Color = Color.Unspecified,
    onSecondaryContainer: Color = Color.Unspecified,
    tertiary: Color = Color.Unspecified,
    onTertiary: Color = Color.Unspecified,
    tertiaryContainer: Color = Color.Unspecified,
    onTertiaryContainer: Color = Color.Unspecified,
    background: Color = Color.Unspecified,
    onBackground: Color = Color.Unspecified,
    surface: Color = Color.Unspecified,
    onSurface: Color = Color.Unspecified,
    surfaceVariant: Color = Color.Unspecified,
    onSurfaceVariant: Color = Color.Unspecified,
    surfaceTint: Color = Color.Unspecified,
    inverseSurface: Color = Color.Unspecified,
    inverseOnSurface: Color = Color.Unspecified,
    error: Color = Color.Unspecified,
    onError: Color = Color.Unspecified,
    errorContainer: Color = Color.Unspecified,
    onErrorContainer: Color = Color.Unspecified,
    outline: Color = Color.Unspecified,
    outlineVariant: Color = Color.Unspecified,
    scrim: Color = Color.Unspecified,
    surfaceBright: Color = Color.Unspecified,
    surfaceContainer: Color = Color.Unspecified,
    surfaceContainerHigh: Color = Color.Unspecified,
    surfaceContainerHighest: Color = Color.Unspecified,
    surfaceContainerLow: Color = Color.Unspecified,
    surfaceContainerLowest: Color = Color.Unspecified,
    surfaceDim: Color = Color.Unspecified,
    primaryFixed: Color = Color.Unspecified,
    primaryFixedDim: Color = Color.Unspecified,
    onPrimaryFixed: Color = Color.Unspecified,
    onPrimaryFixedVariant: Color = Color.Unspecified,
    secondaryFixed: Color = Color.Unspecified,
    secondaryFixedDim: Color = Color.Unspecified,
    onSecondaryFixed: Color = Color.Unspecified,
    onSecondaryFixedVariant: Color = Color.Unspecified,
    tertiaryFixed: Color = Color.Unspecified,
    tertiaryFixedDim: Color = Color.Unspecified,
    onTertiaryFixed: Color = Color.Unspecified,
    onTertiaryFixedVariant: Color = Color.Unspecified,
): ColorScheme = ColorScheme.Any
