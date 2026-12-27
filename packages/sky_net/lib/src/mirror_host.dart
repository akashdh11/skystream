/// Whether [host] is the plugin's mirror host [entry]: the same name or a
/// subdomain of it, without case or a trailing dot; an entry with no dot (a
/// CDN's name, as `nm-cdn`) is one whole label of the host. Mirror hosts get
/// every cookie of the source, clearances included: matched by containment,
/// any host whose name merely contained an entry got them all (a security
/// review, 2026-10-23).
bool mirrorHostMatches(String host, String entry) {
  String bare(String name) {
    final lower = name.trim().toLowerCase();
    return lower.endsWith('.') ? lower.substring(0, lower.length - 1) : lower;
  }

  final name = bare(host);
  final mirror = bare(entry);
  if (mirror.isEmpty) return false;
  if (!mirror.contains('.')) return name.split('.').contains(mirror);
  return name == mirror || name.endsWith('.$mirror');
}
