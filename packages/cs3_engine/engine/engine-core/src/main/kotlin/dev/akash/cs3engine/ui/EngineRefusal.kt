package dev.akash.cs3engine.ui

/**
 * Why the engine itself didn't do what was asked with an extension's screen: the screen closed, or what was pressed is
 * gone. The app goes by this class's name, and never shows [message] as something the extension said.
 */
class EngineRefusal(message: String) : IllegalStateException(message)
