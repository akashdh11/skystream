import 'package:sky_downloads/sky_downloads.dart';
import 'package:test/test.dart';

void main() {
  group('what df says', () {
    const head =
        'Filesystem     Type 1024-blocks     Used Available Capacity Mounted on\n';
    for (final (what, line, room) in [
      (
        'an ordinary drive',
        '/dev/sda2      ext4   61255492 23423412  34686596      41% /\n',
        (free: 34686596 * 1024, largestFile: null),
      ),
      (
        'a stick, whose files end at 4 GB',
        '/dev/sdb1      vfat   30218240 10000000  20218240      34% /media/a/USB STICK\n',
        (free: 20218240 * 1024, largestFile: 4294967295),
      ),
      (
        'a folder of another computer, with a space in its name',
        '//nas/My Films cifs 976762584 500000000 476762584      52% /mnt/My Films\n',
        (free: 476762584 * 1024, largestFile: null),
      ),
      (
        'a full one, where the system has taken what it keeps for itself',
        '/dev/sda2      ext4   61255492 61255492      -100     100% /\n',
        (free: 0, largestFile: null),
      ),
      (
        'one that keeps its size to itself, which is not full',
        '//nas/films    cifs          0        0         0       - /mnt/films\n',
        unknownRoom,
      ),
      ('no line at all', '', unknownRoom),
    ]) {
      test(what, () => expect(roomFromDf('$head$line'), room));
    }

    test('nothing, and something else, say nothing', () {
      expect(roomFromDf(''), unknownRoom);
      expect(roomFromDf('df: /gone: No such file or directory\n'), unknownRoom);
    });
  });

  test('a folder that nobody can be asked about says nothing', () async {
    expect(await roomOnLinux('/no such folder'), unknownRoom);
  });

  test('a drive says how large a file may be there', () {
    expect(largestFileOn('FAT32'), 4294967295);
    expect(largestFileOn('FAT'), 2147483647);
    for (final kind in ['NTFS', 'exFAT', 'exfat', 'ext4', 'fuseblk']) {
      expect(largestFileOn(kind), isNull, reason: kind);
    }
  });

  test('Windows says it of a folder that is there, and of one that is not', () {
    final there = roomOnWindows(r'C:\Windows');
    expect(there.free, greaterThan(0));
    expect(there.largestFile, isNull);
    expect(roomOnWindows(r'C:\no such folder\at all').free, isNull);
  }, testOn: 'windows');

  test('Linux says it of a folder that is there', () async {
    expect((await roomOnLinux('/')).free, greaterThan(0));
  }, testOn: 'linux');
}
