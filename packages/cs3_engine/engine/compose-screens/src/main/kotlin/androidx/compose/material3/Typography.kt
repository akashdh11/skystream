package androidx.compose.material3

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

private fun style(size: Int, weight: Int = 400) = TextStyle(fontSize = size.sp, fontWeight = FontWeight(weight))

/** Material 3's type scale: how large and how heavy, which is what tells a heading. */
class Typography(
    val displayLarge: TextStyle = style(57),
    val displayMedium: TextStyle = style(45),
    val displaySmall: TextStyle = style(36),
    val headlineLarge: TextStyle = style(32),
    val headlineMedium: TextStyle = style(28),
    val headlineSmall: TextStyle = style(24),
    val titleLarge: TextStyle = style(22),
    val titleMedium: TextStyle = style(16, 500),
    val titleSmall: TextStyle = style(14, 500),
    val bodyLarge: TextStyle = style(16),
    val bodyMedium: TextStyle = style(14),
    val bodySmall: TextStyle = style(12),
    val labelLarge: TextStyle = style(14, 500),
    val labelMedium: TextStyle = style(12, 500),
    val labelSmall: TextStyle = style(11, 500),
)
