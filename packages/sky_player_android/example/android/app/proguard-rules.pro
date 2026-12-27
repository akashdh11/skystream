# The device tests look into the engine by reflection, at what an app has no way to and no use for. The engine's
# own rules are in its consumer-rules.pro: nothing that it needs itself belongs here, or this app hides a mistake.
-keep class dev.akash.skyplayer.SkyPlayerAndroidPlugin { *** tools; *** players; }
-keep class dev.akash.skyplayer.Tools { void setSoundFails(...); *** getDisplay(); }
-keep class dev.akash.skyplayer.screen.FrameRateMatcher { void setRatesForTest(...); }
-keep class dev.akash.skyplayer.SkyPlayer { *** screen; *** playback; }
-keep class dev.akash.skyplayer.Playback { *** exo; }
-keep class androidx.media3.exoplayer.ExoPlayerImpl { *** getVideoDecoderCounters(); }
-keep class androidx.media3.exoplayer.DecoderCounters { public int *; void ensureUpdated(); }
-keep class dev.akash.skyplayer.screen.Screen { *** subtitles; }
-keep class dev.akash.skyplayer.subtitles.SubtitleScreen { *** cues; }
-keep class androidx.media3.common.text.Cue { *** text; *** bitmap; }
