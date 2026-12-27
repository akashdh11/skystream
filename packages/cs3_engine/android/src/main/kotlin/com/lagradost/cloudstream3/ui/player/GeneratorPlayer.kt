package com.lagradost.cloudstream3.ui.player

import androidx.fragment.app.Fragment

/** CloudStream's player, by name alone: extensions look for it among the app's fragments, and SkyStream has another one. */
abstract class AbstractPlayerFragment : Fragment()

/** See [AbstractPlayerFragment]. */
class GeneratorPlayer : AbstractPlayerFragment()
