package androidx.compose.ui

/** Where a layout puts its children. Only named: the app lays the page out. */
interface Alignment {
    interface Horizontal
    interface Vertical

    companion object {
        val TopStart: Alignment = Place()
        val TopCenter: Alignment = Place()
        val TopEnd: Alignment = Place()
        val CenterStart: Alignment = Place()
        val Center: Alignment = Place()
        val CenterEnd: Alignment = Place()
        val BottomStart: Alignment = Place()
        val BottomCenter: Alignment = Place()
        val BottomEnd: Alignment = Place()
        val Top: Vertical = Place()
        val CenterVertically: Vertical = Place()
        val Bottom: Vertical = Place()
        val Start: Horizontal = Place()
        val CenterHorizontally: Horizontal = Place()
        val End: Horizontal = Place()
    }
}

private class Place : Alignment, Alignment.Horizontal, Alignment.Vertical
