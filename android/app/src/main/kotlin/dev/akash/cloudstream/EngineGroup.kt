package dev.akash.skystream

import android.content.Context
import androidx.annotation.MainThread
import io.flutter.embedding.engine.FlutterEngineGroup

/**
 * The one group that every Flutter engine of this process comes from: the screen's ([AppFragment])
 * and the one that downloads without a screen (plan 5C).
 *
 * The second engine of a group is spawned from the first. It shares its threads, its code and its
 * graphics context, so that beside the open app it costs next to nothing, where an engine of its
 * own takes 35 to 39 MB. Either may be the first, and either may end before the other.
 */
object EngineGroup {
    private var group: FlutterEngineGroup? = null

    /** Made at the first call, which starts Flutter's own loading, and never again. */
    @MainThread
    fun of(context: Context): FlutterEngineGroup =
        group ?: FlutterEngineGroup(context.applicationContext).also { group = it }
}
