package androidx.compose.foundation.interaction

import androidx.compose.ui.geometry.Offset

interface Interaction

interface PressInteraction : Interaction {
    class Press(val pressPosition: Offset) : PressInteraction
    class Release(val press: Press) : PressInteraction
    class Cancel(val press: Press) : PressInteraction
}

interface FocusInteraction : Interaction {
    class Focus : FocusInteraction
    class Unfocus(val focus: Focus) : FocusInteraction
}
