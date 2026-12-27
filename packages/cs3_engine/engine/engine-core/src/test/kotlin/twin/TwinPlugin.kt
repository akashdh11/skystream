package twin

import android.content.Context
import com.lagradost.cloudstream3.APIHolder
import com.lagradost.cloudstream3.MainAPI
import com.lagradost.cloudstream3.MainActivityEvents
import com.lagradost.cloudstream3.plugins.Plugin
import dev.akash.cs3engine.Carrying
import java.util.concurrent.Callable

/** A plugin outside the engine's own packages, whose frames count as an extension's. */
class TwinPlugin : Plugin(), Callable<Throwable> {
    override fun load(context: Context) {}

    override fun call() = Throwable()
}

/** A helper that two extensions took along. */
class TwinHelper {
    fun fail() = Throwable()
}

/** What only one of them has, which calls it. */
class TwinCaller : Callable<Throwable> {
    override fun call() = TwinHelper().fail()
}

/** A plugin that loads code of its own, which registers what it has. */
class TwinCarrier : Plugin() {
    override fun load(context: Context) {
        Carrying.inside(this).getDeclaredConstructor().newInstance()
    }
}

/** That code: a provider, which listens to the app too. It names no file. */
class TwinInside : MainAPI(), Callable<Throwable>, (Boolean) -> Unit {
    override var name = "Inside"

    init {
        APIHolder.allProviders.add(this)
        MainActivityEvents.afterRepositoryLoadedEvent += this
    }

    override fun call() = Throwable()

    override fun invoke(loaded: Boolean) {}
}
