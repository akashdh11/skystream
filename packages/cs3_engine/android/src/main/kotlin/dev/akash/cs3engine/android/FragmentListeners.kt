package dev.akash.cs3engine.android

import androidx.fragment.app.FragmentManager

/**
 * Extensions may listen to every fragment that the app's activity opens, for CloudStream's player is one. A listener that
 * fails at it, as where a class of that player isn't here, fails at each fragment, whoever's that is: no extension's
 * settings would open any more.
 */
internal object FragmentListeners {
    private const val TELLS = "androidx.fragment.app.FragmentLifecycleCallbacksDispatcher"

    /**
     * Takes out the listener that [error] came from, of [manager] or of a fragment in it, and has the fragment that it
     * failed at go on. True when there was one.
     */
    fun letGo(error: Throwable, manager: FragmentManager): Boolean {
        val places = error.stackTrace
        val failed = places.getOrNull(places.indexOfFirst { it.className == TELLS } - 1)?.className ?: return false
        for (one in managers(manager)) {
            val listener = listeners(one).find { it.isA(failed) } ?: continue
            one.unregisterFragmentLifecycleCallbacks(listener)
            // Any change has Android bring all fragments to where they should be.
            one.beginTransaction().commitAllowingStateLoss()
            return true
        }
        return false
    }

    private fun Any.isA(name: String) = generateSequence<Class<*>>(javaClass) { it.superclass }.any { it.name == name }

    private fun managers(manager: FragmentManager): Sequence<FragmentManager> = sequence {
        yield(manager)
        for (fragment in manager.fragments) if (fragment.isAdded) yieldAll(managers(fragment.childFragmentManager))
    }

    /** The library has no way to ask for them. The app ships it as it is, names and all, and a test holds this to its version. */
    private fun listeners(manager: FragmentManager): List<FragmentManager.FragmentLifecycleCallbacks> {
        fun Any.field(name: String): Any = javaClass.getDeclaredField(name).apply { isAccessible = true }.get(this)!!
        val teller = FragmentManager::class.java.getDeclaredField("mLifecycleCallbacksDispatcher").apply { isAccessible = true }.get(manager)!!
        return (teller.field("lifecycleCallbacks") as List<*>).map { it!!.field("callback") as FragmentManager.FragmentLifecycleCallbacks }
    }
}
