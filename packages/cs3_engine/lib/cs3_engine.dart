/// Runs CloudStream (.cs3) extensions from Flutter.
///
/// One engine per app. Android hosts it in-process, iOS in an embedded OpenJDK
/// Zero VM, and desktop in a Java sidecar process; all three speak the same
/// JSON protocol (see engine/engine-core Engine.kt).
///
/// `Cs3Client` is the engine's client: a worker isolate runs its requests,
/// replies, decoding and result parsers.
library;

export 'src/client/cs3_client.dart'
    show
        Cs3Client,
        Cs3EngineException,
        Cs3Memory,
        Cs3Request,
        Cs3ResultParser,
        Cs3Transport,
        Cs3TransportFactory,
        kCs3DesktopJvmFlags;
