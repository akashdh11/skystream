/// Turns a length read off a TV board, in board pixels, into the dp a TV lays
/// out in.
///
/// The TV boards are drawn at 1920 px for a 960 dp screen, so 1 dp is 2 board
/// px, and a TV lays out in native dp with no app-wide scaling. Phone, tablet
/// and desktop boards are drawn in dp already and need no conversion.
///
/// A TV token is written as `tvPx(<board px>)` so the source reads like the
/// board: a page edge of 96 px is `tvPx(96)`, 48 dp; a poster of 224 px is 112
/// dp; a rail of 72 px is 36 dp. Values the boards give in dp, such as the TV
/// focus ring, are not run through it.
double tvPx(double boardPx) => boardPx / 2;
