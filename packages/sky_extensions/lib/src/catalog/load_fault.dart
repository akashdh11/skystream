/// What the failure rows of the extensions themselves keep (plan 6C, 6C-R3):
/// of one that doesn't load, and of one whose files are gone. In the form every
/// other row has ([CatalogFault.stored]), written here alone, so that a page
/// makes one sentence of it in the person's language.
library;

import '../model/extension_failure.dart';
import 'catalog_fault.dart';

/// What a `load` row keeps of [failure], which ended an extension's load.
String storedLoadFailure(ExtensionFailure failure) =>
    storedLoadFault(_codeOf(failure), failure.message);

/// What a `load` row keeps of [code], with [message] behind it: the
/// extension's own words when it is [CatalogFaultCode.loadFailed], and ours for
/// any other, which no page shows.
String storedLoadFault(CatalogFaultCode code, String message) =>
    CatalogFault(kind: CatalogErrorKind.unexpected, code: code).stored(message);

/// What the `load` row of an extension keeps that hung twice, and is refused
/// until the app starts again (Ruling 2D-29).
final String storedHungTwice = storedLoadFault(
  CatalogFaultCode.hung,
  'It wedged its worker twice: a bridge call ran on past every deadline. '
  'It is off until the app restarts.',
);

/// What the `install` row keeps of an extension whose files are gone.
final String storedFilesMissing = CatalogFault(
  kind: CatalogErrorKind.unexpected,
  code: CatalogFaultCode.filesMissing,
).stored('files missing');

CatalogFaultCode _codeOf(ExtensionFailure failure) => switch (failure) {
  ExtensionOutOfMemory() || ExtensionTooLarge() => CatalogFaultCode.memory,
  ExtensionTimedOut() => CatalogFaultCode.timeout,
  ExtensionFailed(isOurs: false) => CatalogFaultCode.loadFailed,
  // Its worker ended, or the network did, or the app's own code: nothing the
  // extension said.
  _ => CatalogFaultCode.unexpected,
};

/// What [stored], a `load` row's message, says: its fault, and the extension's
/// own words where there are any. A row from before plan 6C, as v2's import
/// left them, is all words.
///
/// The words are a stranger's: redacted, as every row's are, but of any length
/// up to a row's, and with any character in them.
({CatalogFault fault, String? words}) loadFaultOf(String stored) {
  final fault = catalogFaultOf(stored);
  final code = fault.code;
  if (code != null && code != CatalogFaultCode.loadFailed) {
    return (fault: fault, words: null);
  }
  final words = _withoutTrace(catalogMessageOf(stored)).trim();
  return (
    fault: CatalogFault(
      kind: CatalogErrorKind.unexpected,
      code: CatalogFaultCode.loadFailed,
    ),
    words: words.isEmpty ? null : words,
  );
}

/// [words] without the calls that led to the error, which an engine writes
/// under it, a line for each: "Error: No address" and not where in the script.
/// And without the files that Android's class loader names behind a class that it
/// didn't find. Both stay in the row, for whoever looks for the fault.
String _withoutTrace(String words) {
  final said = words.split(_classPath).first;
  final trace = _trace.firstMatch(said);
  return trace == null ? said : said.substring(0, trace.start);
}

/// `Didn't find class "a.B" on path: DexPathList[[zip file "/data/user/0/…`.
const String _classPath = ' on path: DexPathList[';

/// The first line of a trace: QuickJS's and V8's `    at name (file:1:2)`, and
/// the JVM's, which starts with a tab. Where nothing stands before it, only one
/// that names its place, `(file:1`: a sentence may begin with "at" too.
final RegExp _trace = RegExp(
  r'^[ \t]*at[ \t][^\n]*\([^\n)]*:\d|\n[ \t]*at[ \t]',
);
