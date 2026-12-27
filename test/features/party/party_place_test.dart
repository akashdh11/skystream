// Where the party has a place of its own beside the film.
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass, NfSizes;
import 'package:skystream/features/player/presentation/screen/party/party_room.dart';

void main() {
  test('it is as wide as the other panels at the side, in a window that leaves '
      'the film enough', () {
    for (final device in [DeviceClass.desktop, DeviceClass.tablet]) {
      expect(PartyRoom.width, NfSizes.forDevice(device).sideSheetWidth);
      expect(PartyRoom.fits(device, 979), isFalse);
      expect(PartyRoom.fits(device, 980), isTrue);
    }
    for (final device in [DeviceClass.phone, DeviceClass.tv]) {
      expect(PartyRoom.fits(device, 1920), isFalse);
    }
  });
}
