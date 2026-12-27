/// A TMDB title's kind. Its [name] is its segment in TMDB's paths
/// (`/movie/{id}`, `/tv/{id}`).
///
/// The metadata clients' models take it, and so does plan 3K's `TmdbTitle`:
/// one kind, with nothing to map between two (plan 3A, Ruling 3A-4).
enum TmdbKind { movie, tv }
