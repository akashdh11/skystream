package androidx.compose.ui.layout

interface ContentScale {
    companion object {
        val Crop: ContentScale = Scale()
        val Fit: ContentScale = Scale()
        val FillHeight: ContentScale = Scale()
        val FillWidth: ContentScale = Scale()
        val Inside: ContentScale = Scale()
        val None: ContentScale = Scale()
        val FillBounds: ContentScale = Scale()
    }
}

private class Scale : ContentScale
