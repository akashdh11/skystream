import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/common/widgets/quiet_row.dart' show nameInParts;

void main() {
  test("a file's name may be parted between its words, and no number is", () {
    for (final (name, parts) in [
      (
        'Film.2024.2160p.WEB-DL.DDP5.1.H.264-Halo',
        ['Film.', '2024.', '2160p.', 'WEB-DL.', 'DDP5.1.', 'H.264-Halo'],
      ),
      ('film_name_720p', ['film_', 'name_', '720p']),
      ('1.25×', ['1.25×']),
      ('Dr. Harbour... and so on', ['Dr. Harbour... and so on']),
      ('.hidden.', ['.hidden.']),
    ]) {
      expect(nameInParts(name).split('\u200B'), parts, reason: name);
    }
  });
}
