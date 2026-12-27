# Our Matroska extractor sits in Media3's own package, because it uses classes
# only that package can see. A minified app must keep the package whole.
-keep class androidx.media3.extractor.mkv.** { *; }

# FFmpeg's native code makes this buffer larger, and asks for its method by name.
-keep class androidx.media3.decoder.SimpleDecoderOutputBuffer { *; }

# Our decoders for old formats (tool/old_formats/jni.c) are found by the names of this class and its methods.
-keep class dev.akash.skyplayer.decode.OldFormats { native <methods>; }
