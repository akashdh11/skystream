import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show NfContext, NfFace;
import 'package:skystream/features/party/domain/party_line.dart' show PartyNow;
import 'package:skystream/features/party/presentation/party_words.dart'
    show partyFaceOf;

/// Somebody's face, with a small crown for the host. It says nothing to a screen
/// reader: their name stands beside it.
class PartyFace extends StatelessWidget {
  const PartyFace(
    this.now,
    this.id, {
    super.key,
    required this.size,
    this.isHost = false,
  });

  final PartyNow now;
  final String id;
  final double size;
  final bool isHost;

  @override
  Widget build(BuildContext context) {
    final face = NfFace(partyFaceOf(now, id), size: size);
    if (!isHost) return face;
    final colors = context.nf.colors;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          face,
          PositionedDirectional(
            end: -size / 10,
            bottom: -size / 10,
            child: CustomPaint(
              size: Size.square(size * .45),
              painter: _Crown(gold: colors.skip, rim: colors.sheet),
            ),
          ),
        ],
      ),
    );
  }
}

class _Crown extends CustomPainter {
  const _Crown({required this.gold, required this.rim});

  final Color gold, rim;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 20)
      ..drawCircle(const Offset(10, 10), 10, Paint()..color = rim)
      ..drawPath(
        Path()
          ..moveTo(4, 6.5)
          ..lineTo(7.4, 9.4)
          ..lineTo(10, 5)
          ..lineTo(12.6, 9.4)
          ..lineTo(16, 6.5)
          ..lineTo(14.8, 14.5)
          ..lineTo(5.2, 14.5)
          ..close(),
        Paint()
          ..color = gold
          ..strokeJoin = StrokeJoin.round,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Crown old) => old.gold != gold || old.rim != rim;
}
