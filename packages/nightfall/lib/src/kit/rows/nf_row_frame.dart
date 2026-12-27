/// What a row in a list draws of the card it lies in, off a TV.
enum NfRowFrame {
  /// Its part of its group's card, and the line to the next row.
  group,

  /// The line to the next row: the card is the page's, round all it holds.
  line,

  /// Nothing, as in a list to choose from, where the row that is chosen is
  /// filled.
  none,
}
