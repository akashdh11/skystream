/// What a list that is built as it scrolls gives as its `semanticChildCount`,
/// so that a screen reader says no place in it.
///
/// Flutter's engine for Android counts a child's place among the children that
/// are built just now, not in the list: heard from TalkBack, the eighth film of
/// twenty was "3 of 20" (Flutter 3.50, plan 7C). No place is better than a
/// wrong one. A list that is always built whole may give its own count.
const int kNoListCount = 0;
