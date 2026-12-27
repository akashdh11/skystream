package androidx.compose.ui

import androidx.compose.runtime.Composer

/** No modifier of ours is composed: each is what it is. */
fun Composer.materializeModifier(modifier: Modifier): Modifier = modifier
