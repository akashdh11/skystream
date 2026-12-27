import 'package:go_router/go_router.dart'
    show GoRouter, StatefulNavigationShell;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;

part 'shell_branch_switcher.g.dart';

/// Chooses a tab of the shell as a tap on that tab does, but for a tap on the
/// open one at its first page, which takes the page to its top instead
/// (`goToPageTop`).
///
/// The shell hands over its go_router `StatefulNavigationShell` with [attach]
/// each time it builds, so the one held here is the one that knows which tab is
/// showing. [goTab] then reads a choice as a tap would:
/// - **another tab** comes back with the pages it had open, and a tab that was
///   never opened starts at its first page;
/// - **the tab already showing** goes back to its first page, and what was
///   opened on it is dropped;
/// - **no shell yet** (nothing has built it) goes to the tab's own location,
///   which builds the shell on that tab.
///
/// The app navigator and the navigation chrome (1E-8) both choose tabs through
/// this one object, so a tab is chosen the same way wherever the choice comes
/// from.
///
/// ## Two limits
///
/// - **One [goTab] a frame.** The shell it holds is the one the last build made,
///   and it knows the tab that was showing then. A second choice before the next
///   build does not see the first: with Settings showing a page pushed on it,
///   `goTab(home)` and then `goTab(settings)` in one frame read the second as a
///   tap on the tab that is showing, and Settings opens at its first page,
///   where one choice a frame brings it back with its page. The last choice is
///   where the app ends up. Nothing needs two.
/// - **A shell that has gone.** [attach] is never undone. A shell that has been
///   replaced or removed, as at a restart before the next build, is still held,
///   and go_router's `goBranch` on it falls back to `go` to the tab's first
///   location (`StatefulNavigationShell.goBranch`): the tab opens at its first
///   page, and not with the pages it had. The next build attaches the new shell.
class ShellBranchSwitcher {
  StatefulNavigationShell? _shell;

  /// Remembers [shell] as the shell that [goTab] switches.
  ///
  /// A go_router shell is a new widget each time the router rebuilds it, and it
  /// knows which tab was showing when it was made. So `AppShell` calls this on
  /// every build, and the switcher always holds the latest.
  void attach(StatefulNavigationShell shell) => _shell = shell;

  /// Goes to the tab [d]; on the open one, to its first page.
  ///
  /// [router] is only for the time before any shell has been [attach]ed.
  void goTab(AppDestination d, GoRouter router) {
    final shell = _shell;
    if (shell == null) {
      router.go(d.path);
      return;
    }
    shell.goBranch(
      d.branchIndex,
      initialLocation: d.branchIndex == shell.currentIndex,
    );
  }
}

/// The app's one [ShellBranchSwitcher]: the shell attaches itself to it, and
/// the app navigator switches tabs through it.
///
/// It is kept alive, so the switcher that the shell attached to when it first
/// built is the one the navigator reaches later.
@Riverpod(keepAlive: true)
ShellBranchSwitcher shellBranchSwitcher(Ref ref) => ShellBranchSwitcher();
