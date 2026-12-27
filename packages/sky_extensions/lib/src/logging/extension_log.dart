/// Where an extension's log lines go. [warning] marks a line the person
/// should be able to find again.
typedef ExtensionLog = void Function(String line, {bool warning});
