import 'package:open_file/open_file.dart' show OpenResult, ResultType;
import 'package:skystream/common/playback/external_call.dart';
import 'package:skystream/common/playback/external_outcome.dart';

/// Starts iOS's players, each by an address of its own, and by the system's
/// sheet for a file.
final class IosPlayers {
  const IosPlayers({
    required this.canOpen,
    required this.open,
    required this.openIn,
  });

  /// Whether an app here takes the address.
  final Future<bool> Function(Uri address) canOpen;

  /// Opens the address, and says whether an app took it.
  final Future<bool> Function(Uri address) open;

  /// Shows the sheet for the file at a path, and answers once it is up.
  final Future<OpenResult> Function(String path) openIn;

  /// How long a person may take: iOS can ask first whether this app may open
  /// the other one, and answers only then.
  static const _askLimit = Duration(minutes: 1);

  Future<ExternalOutcome> openAddress(IosAddressCall call) async {
    final address = Uri.parse(call.address);
    if (!await canOpen(address).timeout(externalAnswerLimit)) {
      return ExternalOutcome.notInstalled;
    }
    return await open(address).timeout(_askLimit)
        ? ExternalOutcome.started
        : ExternalOutcome.failed;
  }

  Future<ExternalOutcome> openFile(IosOpenInCall call) async {
    final player = Uri.parse('${call.scheme}://');
    if (!await canOpen(player).timeout(externalAnswerLimit)) {
      return ExternalOutcome.notInstalled;
    }
    final sheet = await openIn(call.path).timeout(externalAnswerLimit);
    return sheet.type == ResultType.done
        ? ExternalOutcome.started
        : ExternalOutcome.failed;
  }
}
