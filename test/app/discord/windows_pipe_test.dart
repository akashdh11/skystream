// Windows' pipe over calls that a test answers. Over Windows' own calls it is
// windows_pipe_real_test.dart.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/app/discord/windows_pipe.dart';

class _Calls implements PipeCalls {
  final taken = <int>[];
  final comes = <int>[];
  int room = 1000;
  bool isGone = false;
  int closed = 0;

  @override
  int? open(String path) => path == 'there' ? 7 : null;

  @override
  int? waiting(int pipe) => isGone ? null : comes.length;

  @override
  Uint8List? read(int pipe, int count) {
    final bytes = Uint8List.fromList(comes.sublist(0, count));
    comes.removeRange(0, count);
    return bytes;
  }

  @override
  int? write(int pipe, Uint8List bytes) {
    if (isGone) return null;
    final count = bytes.length < room ? bytes.length : room;
    taken.addAll(bytes.take(count));
    room -= count;
    return count;
  }

  @override
  void close(int pipe) => closed++;
}

void main() {
  late _Calls calls;
  setUp(() => calls = _Calls());

  testWidgets('there is none where nobody listens', (tester) async {
    expect(WindowsPipe.open('gone', calls: calls), isNull);
  });

  testWidgets('a full pipe gets the rest later, in order', (tester) async {
    final pipe = WindowsPipe.open('there', calls: calls)!;
    calls.room = 2;
    pipe
      ..send(Uint8List.fromList([1, 2, 3]))
      ..send(Uint8List.fromList([4, 5]));
    expect(calls.taken, [1, 2]);
    await tester.pump(WindowsPipe.turn);
    expect(calls.taken, [1, 2]);
    calls.room = 100;
    await tester.pump(WindowsPipe.turn);
    expect(calls.taken, [1, 2, 3, 4, 5]);
    await tester.pump(WindowsPipe.turn);
    expect(calls.taken, [1, 2, 3, 4, 5]);
    pipe.close();
  });

  testWidgets('what comes is told, and its end once', (tester) async {
    final pipe = WindowsPipe.open('there', calls: calls)!;
    final said = <int>[];
    var ends = 0;
    pipe.said.listen(said.addAll, onDone: () => ends++);
    calls.comes.addAll([1, 2, 3]);
    await tester.pump(WindowsPipe.turn);
    expect(said, [1, 2, 3]);

    calls.isGone = true;
    await tester.pump(WindowsPipe.turn);
    await tester.pump(WindowsPipe.turn);
    expect(ends, 1);
    pipe
      ..send(Uint8List(1))
      ..close();
    expect(calls.closed, 1);
  });

  testWidgets('a write that fails ends it', (tester) async {
    final pipe = WindowsPipe.open('there', calls: calls)!;
    var isOver = false;
    pipe.said.listen((_) {}, onDone: () => isOver = true);
    calls.isGone = true;
    pipe.send(Uint8List(3));
    await tester.pump(Duration.zero);
    expect(isOver, isTrue);
    expect(calls.closed, 1);
  });
}
