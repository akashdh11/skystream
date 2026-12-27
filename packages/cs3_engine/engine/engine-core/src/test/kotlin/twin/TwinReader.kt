package twin

import android.content.Context
import com.lagradost.cloudstream3.mapper
import com.lagradost.cloudstream3.plugins.Plugin
import dev.akash.cs3engine.Midway
import java.util.concurrent.Callable

/** An extension that reads a site's JSON into data classes of its own, as most do. */
class TwinReader : Plugin(), Callable<String> {
    override fun load(context: Context) {}

    override fun call(): String =
        mapper.readValue("""{"title":"one","parts":[{"number":1},{"number":2}]}""", TwinTitle::class.java).toString()
}

data class TwinTitle(val title: String, val parts: List<TwinPart>, val note: String = "none")

data class TwinPart(val number: Int, val name: String = "part") {
    init {
        Midway.reached(number)
    }
}
