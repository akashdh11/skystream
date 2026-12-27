/// The address a card or a slide lists its title by (plan 3E, Ruling
/// 3E-41(a); R3-15): the one rule the grid page's cards, Home's hero and
/// Home's rails share.
library;

import 'package:sky_core/sky_core.dart'
    show AniListTitle, ProviderTitle, TitleTarget, titleKeyOf;

/// The address a card or a slide lists [target] by, which its bookmark is
/// made from (`Bookmark.madeFrom`) and its state read by
/// (`bookmarkMadeFromProvider`; R3-15's second key): a provider title's own
/// address; an AniList title's `anilist:<id>`, the form `aniListItemOf`
/// gives and Continue watching reads (plan 3F, Ruling 3F-6); else the
/// title's key, which a Stremio or a TMDB target holds (`titleKeyOf`).
///
/// An AniList title's address is never its history key, which only its
/// checked load knows (3K's M8): a bookmark made from its card takes its key
/// from that load (`BookmarkToggle.add`), the TMDB title's it opened, else,
/// shown from AniList's own details, this address (plan 3F, Ruling 3F-51);
/// and `titleKeyOf` gives none. None for a blank address, from which no
/// bookmark is made: a card or a slide with none offers no bookmark (Task
/// 3E-5). A title's name is never its address: a listing may call one title
/// by two names. An address is kept as its source gave it, byte for byte,
/// spaces and all, since a bookmark made from it is found again by it.
String? listingAddressOf(TitleTarget target) {
  final address = switch (target) {
    ProviderTitle(:final address) => address,
    AniListTitle(:final id) => 'anilist:$id',
    _ => titleKeyOf(target),
  };
  return address == null || address.trim().isEmpty ? null : address;
}
