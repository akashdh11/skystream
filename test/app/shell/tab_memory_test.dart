// What this file covers: TabMemory (its buckets, its limit of 32, forgetting a
// page, how the container's memory is found), TabPage (what it gives its page,
// where it gives nothing, and what it forgets when its page ends: 1E Ruling
// 41), and a tab's root among its pages (plan 3B, Rulings 3B-15 and 3B-16): the
// insets a pushed page puts over its own, and the cover that a root page hands
// its route's secondary animation, which the shell's chrome fades with. The
// container's own behaviour, what it mounts and what the tabs keep through a
// switch, is in current_tab_container_test.dart.
//
// Plan 3E (Task 3E-1a; Ruling 3E-2): a page's kept list, a grid's list kept
// across a tab return, ends with the page too. Its case runs under a provider
// container of its own, with the app's kept lists; every other case runs with
// no provider scope, where a page forgets no list. Task 3E-9b (Ruling 3E-5):
// a root page notes its key for its branch, which the shell reads to forget
// Home's root page when Home's feed drops (current_tab_container_test.dart).
//
// Plan 3F (its final review, lens C's finding 2): a mounted root keeps its
// screen and its place when the memory's limit lets its bucket go.
import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, UncontrolledProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, FocusMemory, NfTheme;
import 'package:sky_core/sky_core.dart' show ProviderSectionGrid;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/shell/current_tab_container.dart';
import 'package:skystream/app/shell/tab_memory.dart';
import 'package:skystream/app/shell/tab_root_cover.dart';
import 'package:skystream/common/browse/kept_lists.dart';
import 'package:skystream/common/navigation/shell_insets.dart';

import '../../support/grid_fakes.dart' show gridItems;
import 'support/shell_harness.dart';

void main() {
  group('TabMemory', () {
    test('gives a page key the same bucket every time, and another key another one', () {
      final memory = TabMemory();
      final a = memory.bucketFor(const ValueKey<String>('/a'));
      expect(memory.bucketFor(const ValueKey<String>('/a')), same(a));
      expect(memory.bucketFor(const ValueKey<String>('/b')), isNot(same(a)));
    });

    test('names a page by the value of a ValueKey, and by itself for any other key', () {
      final memory = TabMemory();
      // Another object, equal in value: go_router builds its page keys anew
      // when it parses a location again, as after a restart.
      final sameValue = ValueKey<String>(['/', 'a'].join());
      expect(
        memory.bucketFor(sameValue),
        same(memory.bucketFor(const ValueKey<String>('/a'))),
      );
      final unique = UniqueKey();
      expect(memory.bucketFor(unique), same(memory.bucketFor(unique)));
      expect(
        memory.bucketFor(UniqueKey()),
        isNot(same(memory.bucketFor(unique))),
      );
    });

    test(
      'keeps 32 buckets, and the 33rd pushes out the one used least recently',
      () {
        final memory = TabMemory();
        final keys = [for (var i = 0; i < 33; i++) ValueKey<int>(i)];
        final first = [for (final k in keys.take(32)) memory.bucketFor(k)];
        for (var i = 0; i < 32; i++) {
          expect(memory.bucketFor(keys[i]), same(first[i]), reason: 'page $i');
        }
        memory.bucketFor(keys[32]);
        expect(
          memory.bucketFor(keys[1]),
          same(first[1]),
          reason: 'the second page is still there',
        );
        expect(
          memory.bucketFor(keys[0]),
          isNot(same(first[0])),
          reason: 'the first page was the least recently used',
        );
      },
    );

    test('a bucket that is asked for again is the last one out', () {
      final memory = TabMemory();
      final keys = [for (var i = 0; i < 33; i++) ValueKey<int>(i)];
      final buckets = [for (final k in keys.take(32)) memory.bucketFor(k)];
      // Page 0 is used again, so page 1 is now the one used least recently.
      memory.bucketFor(keys[0]);
      // The 33rd page pushes out page 1, and not page 0, which came first.
      memory.bucketFor(keys[32]);
      expect(
        memory.bucketFor(keys[0]),
        same(buckets[0]),
        reason: 'page 0 stays',
      );
      expect(
        memory.bucketFor(keys[2]),
        same(buckets[2]),
        reason: 'page 2 stays',
      );
      // Last, because asking for a page that went makes a new bucket for it.
      expect(
        memory.bucketFor(keys[1]),
        isNot(same(buckets[1])),
        reason: 'page 1 went',
      );
    });

    test('forget drops the bucket of one page and no other', () {
      final memory = TabMemory();
      final a = memory.bucketFor(const ValueKey<String>('/a'));
      final b = memory.bucketFor(const ValueKey<String>('/b'));
      memory.forget(const ValueKey<String>('/a'));
      expect(memory.bucketFor(const ValueKey<String>('/b')), same(b));
      expect(
        memory.bucketFor(const ValueKey<String>('/a')),
        isNot(same(a)),
        reason: 'a new bucket: what the old one held is gone',
      );
    });

    test('forget frees a place, so the next page pushes nobody out', () {
      final memory = TabMemory();
      final keys = [for (var i = 0; i < 33; i++) ValueKey<int>(i)];
      final buckets = [for (final k in keys.take(32)) memory.bucketFor(k)];
      memory.forget(keys[5]);
      // Thirty-one buckets are left, so the 33rd page makes 32.
      memory.bucketFor(keys[32]);
      for (var i = 0; i < 32; i++) {
        if (i == 5) continue;
        expect(memory.bucketFor(keys[i]), same(buckets[i]), reason: 'page $i');
      }
    });

    test('forget of a page that has no bucket does nothing', () {
      final memory = TabMemory();
      final a = memory.bucketFor(const ValueKey<String>('/a'));
      memory.forget(const ValueKey<String>('/never'));
      expect(memory.bucketFor(const ValueKey<String>('/a')), same(a));
    });

    testWidgets(
      'maybeOf finds the container\'s memory from a page below it, and none outside a shell',
      (tester) async {
        final router = shellRouter([shellTab('/a', (_) => const Text('a'))]);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        expect(TabMemory.maybeOf(tester.element(find.text('a'))), isNotNull);
        late BuildContext outside;
        await pumpNf(
          tester,
          Builder(
            builder: (c) {
              outside = c;
              return const SizedBox();
            },
          ),
        );
        expect(TabMemory.maybeOf(outside), isNull);
      },
    );

    testWidgets(
      'the container keeps one memory for as long as the shell lives, through every tab switch',
      (tester) async {
        final seen = <TabMemory?>[];
        Widget page(String label) => Builder(
          builder: (c) {
            seen.add(TabMemory.maybeOf(c));
            return Text(label);
          },
        );
        final router = shellRouter([
          shellTab('/a', (_) => page('a')),
          shellTab('/b', (_) => page('b')),
        ]);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        await goBranch(tester, 1);
        await goBranch(tester, 0);
        await goBranch(tester, 1);
        expect(
          seen.length,
          greaterThanOrEqualTo(4),
          reason: 'a, b, a and b were built',
        );
        expect(seen.first, isNotNull);
        expect(
          seen.toSet(),
          hasLength(1),
          reason: 'the same memory every time',
        );
      },
    );
  });

  group('TabPage', () {
    testWidgets(
      'outside a shell it is its child: no storage of its own and no memory',
      (tester) async {
        late BuildContext route;
        late BuildContext page;
        await pumpNf(
          tester,
          Builder(
            builder: (c) {
              route = c;
              return TabPage(
                pageKey: const ValueKey<String>('/x'),
                child: Builder(
                  builder: (c) {
                    page = c;
                    return const SizedBox();
                  },
                ),
              );
            },
          ),
        );
        expect(TabMemory.maybeOf(page), isNull);
        expect(
          PageStorage.of(page),
          same(PageStorage.of(route)),
          reason: 'the route\'s own bucket',
        );
        expect(
          find.descendant(
            of: find.byType(TabPage),
            matching: find.byType(PageStorage),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'in a shell it gives its child the memory\'s bucket for its page key',
      (tester) async {
        late BuildContext page;
        late LocalKey key;
        final router = shellRouter([
          shellTab('/a', (s) {
            key = s.pageKey;
            return TabPage(
              pageKey: s.pageKey,
              child: Builder(
                builder: (c) {
                  page = c;
                  return const SizedBox();
                },
              ),
            );
          }),
        ]);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        expect(
          PageStorage.of(page),
          same(TabMemory.maybeOf(page)!.bucketFor(key)),
        );
      },
    );

    testWidgets('a page on the root navigator, over the shell, has no memory', (
      tester,
    ) async {
      final rootKey = GlobalKey<NavigatorState>();
      late BuildContext over;
      final router = shellRouter(
        [shellTab('/a', (_) => const Text('a'))],
        rootKey: rootKey,
        over: [
          GoRoute(
            path: '/over',
            parentNavigatorKey: rootKey,
            builder: (c, s) => Builder(
              builder: (c) {
                over = c;
                return const Text('over');
              },
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pumpNfRouter(tester, (_) => router);
      expect(TabMemory.maybeOf(tester.element(find.text('a'))), isNotNull);
      unawaited(router.push('/over'));
      await tester.pumpAndSettle();
      expect(find.text('over'), findsOneWidget);
      expect(TabMemory.maybeOf(over), isNull);
    });
  });

  // 1E Ruling 41: a page's memory ends with the page, and a tab switch ends no
  // page. Both memories are read directly here; the scroll and the focus a user
  // sees come back, or do not, in current_tab_container_test.dart.
  group('TabPage forgets a page when it ends, and only then', () {
    testWidgets(
      'a page that is popped forgets its bucket and its focus memory',
      (tester) async {
        late LocalKey key;
        late BuildContext page;
        final router = _subRouter((k, c) {
          key = k;
          page = c;
        });
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        final memory = TabMemory.maybeOf(page)!;
        final focus = FocusMemory.of(page);
        final bucket = memory.bucketFor(key);
        focus.remember(key, 'row', 'stop');
        // The page under it is covered, so it is offstage.
        final root = tester.element(find.text('a', skipOffstage: false));
        final rootKey = FocusMemory.routeKeyOf(root) as LocalKey;
        final rootBucket = memory.bucketFor(rootKey);
        focus.remember(rootKey, 'row', 'root-stop');

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('sub'), findsNothing);
        expect(
          memory.bucketFor(key),
          isNot(same(bucket)),
          reason: 'its bucket went',
        );
        expect(focus.lastStop(key, 'row'), isNull, reason: 'its focus went');
        expect(
          memory.bucketFor(rootKey),
          same(rootBucket),
          reason: 'the page under it keeps its bucket',
        );
        expect(focus.lastStop(rootKey, 'row'), 'root-stop');
      },
    );

    testWidgets(
      'a page that is replaced forgets both, and the page that replaces it keeps its own',
      (tester) async {
        final keys = <LocalKey>[];
        late BuildContext page;
        final router = _subRouter((k, c) {
          if (keys.isEmpty || keys.last != k) keys.add(k);
          page = c;
        });
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        final memory = TabMemory.maybeOf(page)!;
        final focus = FocusMemory.of(page);
        final first = memory.bucketFor(keys.single);
        focus.remember(keys.single, 'row', 'first');

        unawaited(router.pushReplacement('/a/sub'));
        // The new page is built, and the replaced one is still leaving.
        await tester.pump();
        expect(keys, hasLength(2), reason: 'a page with a key of its own');
        final second = memory.bucketFor(keys.last);
        focus.remember(keys.last, 'row', 'second');
        await tester.pumpAndSettle();
        expect(
          memory.bucketFor(keys.first),
          isNot(same(first)),
          reason: 'the replaced page\'s bucket went',
        );
        expect(focus.lastStop(keys.first, 'row'), isNull);
        expect(memory.bucketFor(keys.last), same(second));
        expect(focus.lastStop(keys.last, 'row'), 'second');
      },
    );

    testWidgets(
      'a page that was there when the shell was first built is forgotten when it is popped',
      (tester) async {
        late LocalKey key;
        late BuildContext page;
        // A link, or a restore, opens the app on the page.
        final router = _subRouter((k, c) {
          key = k;
          page = c;
        }, initialLocation: '/a/sub');
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        expect(find.text('sub'), findsOneWidget);
        final memory = TabMemory.maybeOf(page)!;
        final focus = FocusMemory.of(page);
        final bucket = memory.bucketFor(key);
        focus.remember(key, 'row', 'stop');

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('sub'), findsNothing);
        expect(memory.bucketFor(key), isNot(same(bucket)));
        expect(focus.lastStop(key, 'row'), isNull);
      },
    );

    testWidgets(
      'a tab switch forgets nothing, of a tab root or of a page pushed on it',
      (tester) async {
        final keys = <LocalKey>[];
        late BuildContext sub;
        late BuildContext root;
        final router = _subRouter((k, c) {
          keys
            ..clear()
            ..add(k);
          sub = c;
        });
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        root = tester.element(find.text('a'));
        final rootKey = FocusMemory.routeKeyOf(root) as LocalKey;
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        final memory = TabMemory.maybeOf(sub)!;
        final focus = FocusMemory.of(sub);
        final subKey = keys.single;
        final rootBucket = memory.bucketFor(rootKey);
        final subBucket = memory.bucketFor(subKey);
        focus.remember(rootKey, 'row', 'root-stop');
        focus.remember(subKey, 'row', 'sub-stop');

        await goBranch(tester, 1);
        await goBranch(tester, 0);
        await goBranch(tester, 1);
        await goBranch(tester, 0);
        expect(memory.bucketFor(rootKey), same(rootBucket));
        expect(memory.bucketFor(subKey), same(subBucket));
        expect(focus.lastStop(rootKey, 'row'), 'root-stop');
        expect(focus.lastStop(subKey, 'row'), 'sub-stop');
      },
    );

    // Plan 3E (Ruling 3E-2): the kept lists, read from the provider container
    // above as the page is built, by the route key a grid's controller is
    // keyed on, which is the page's key.
    testWidgets(
      'a page popped while its tab is current forgets its kept list, and a tab switch forgets none',
      (tester) async {
        final container = ProviderContainer.test();
        late LocalKey key;
        late BuildContext page;
        final router = _subRouter((k, c) {
          key = k;
          page = c;
        });
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          above: (app) =>
              UncontrolledProviderScope(container: container, child: app),
        );
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        final lists = container.read(keptListsProvider);
        final subKey = FocusMemory.routeKeyOf(page);
        expect(subKey, key, reason: "the grid's key is the page's");
        final root = tester.element(find.text('a', skipOffstage: false));
        final rootKey = FocusMemory.routeKeyOf(root);
        final subList = _keptList(from: 0);
        final rootList = _keptList(from: 100);
        lists
          ..keep(subKey, subList)
          ..keep(rootKey, rootList);

        await goBranch(tester, 1);
        await goBranch(tester, 0);
        expect(find.text('sub'), findsOneWidget);
        expect(lists.read(subKey), same(subList), reason: 'a switch ends none');
        expect(lists.read(rootKey), same(rootList));

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('sub'), findsNothing);
        expect(lists.read(subKey), isNull, reason: 'its list went with it');
        expect(
          lists.read(rootKey),
          same(rootList),
          reason: 'the page under it keeps its list',
        );
      },
    );

    // The tests above run on builder routes, which go_router makes Material
    // pages in the harness's default theme (it recognises material_ui's
    // MaterialApp, plan 2U), and settle before they read what went. The app's
    // pages are MaterialPages with the theme's 200 ms fade, and a popped page
    // stays mounted until it has faded, about 224 ms after the pop. It forgets
    // when it goes, and not before (1E Ruling 41), and a page of the same key
    // opened again in that time is the documented race (1E Ruling 45). This
    // test runs on the real fade.
    testWidgets(
      'on MaterialPage routes a pop is forgotten once the route is gone, and a page opened again while the old one fades shows its old offset',
      (tester) async {
        _leaves.clear();
        final router = shellRouter([
          shellTab(
            '/a',
            (s) => TabPage(pageKey: s.pageKey, child: const Text('a')),
            routes: [
              GoRoute(
                path: 'sub',
                pageBuilder: (c, s) => MaterialPage<void>(
                  key: s.pageKey,
                  child: TabPage(pageKey: s.pageKey, child: const _Leaf()),
                ),
              ),
            ],
          ),
        ]);
        addTearDown(router.dispose);
        await pumpNfRouter(
          tester,
          (_) => router,
          theme: NfTheme.build(device: DeviceClass.phone),
        );

        // By `go`, so that the page's key is the route's own and a page opened
        // again finds it: a pushed page has a key of its own each time.
        router.go('/a/sub');
        await tester.pumpAndSettle();
        final first = _leaves.single;
        first.controller.jumpTo(300);
        final memory = TabMemory.maybeOf(first.context)!;
        final focus = FocusMemory.of(first.context);
        final key = FocusMemory.routeKeyOf(first.context) as LocalKey;
        final bucket = memory.bucketFor(key);
        focus.remember(key, 'row', 'stop');

        // A pop is forgotten once the route is gone, and not while it fades.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byType(_Leaf), findsOneWidget, reason: 'still fading out');
        expect(
          memory.bucketFor(key),
          same(bucket),
          reason: 'not yet forgotten',
        );
        expect(focus.lastStop(key, 'row'), 'stop');
        await tester.pumpAndSettle();
        expect(find.byType(_Leaf), findsNothing);
        expect(
          memory.bucketFor(key),
          isNot(same(bucket)),
          reason: 'its bucket went with the route',
        );
        expect(focus.lastStop(key, 'row'), isNull, reason: 'and its focus');

        // Opened again once the route is gone, it starts at the top.
        router.go('/a/sub');
        await tester.pumpAndSettle();
        final second = _leaves.last;
        expect(second.controller.offset, 0, reason: 'afresh');

        // Opened again while the old one fades: it finds the old one's bucket,
        // and shows the old offset (the race of Ruling 45).
        second.controller.jumpTo(300);
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        router.go('/a/sub');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 20));
        final third = _leaves.last;
        expect(third, isNot(same(second)), reason: 'a page of its own');
        expect(third.controller.offset, 300, reason: 'the old offset');
        // And the old page, going, takes the memory from the new one.
        final shared = PageStorage.of(third.context);
        await tester.pumpAndSettle();
        expect(find.byType(_Leaf), findsOneWidget);
        expect(
          memory.bucketFor(key),
          isNot(same(shared)),
          reason: 'the new page lost its memory when the old one went',
        );
      },
    );
  });

  // Plan 3B (Rulings 3B-15 and 3B-16): the shell publishes its chrome's
  // footprint to every page of a tab, and a page pushed on the tab puts zero
  // over it, so the root page's insets never change. A root page hands the
  // shell's cover its route's secondary animation, which a push, a pop and a
  // back gesture drive, and the chrome fades with it.
  group('a tab\'s root among its pages', () {
    testWidgets(
      'a TabPage that is not a root puts zero insets over its page, and a root leaves the shell\'s',
      (tester) async {
        final cover = TabRootCover();
        addTearDown(cover.dispose);
        final pages = <String, BuildContext>{};
        final router = _coveredRouter(cover, pages);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        expect(ShellInsets.of(pages['a']!), _footprint, reason: 'a root');
        unawaited(router.push('/a/sub'));
        // The push's first frame: the page is built, and the root is still
        // on show under it.
        await tester.pump();
        expect(
          ShellInsets.of(pages['sub']!),
          EdgeInsetsDirectional.zero,
          reason: 'a pushed page, from its first frame',
        );
        expect(ShellInsets.of(pages['a']!), _footprint, reason: 'the root');
        await tester.pumpAndSettle();
        expect(ShellInsets.of(pages['sub']!), EdgeInsetsDirectional.zero);
        expect(ShellInsets.of(pages['a']!), _footprint);
        // The zero is inside the page's storage: the page keeps its bucket,
        // and the nearest insets above the page lie below its PageStorage.
        final memory = TabMemory.maybeOf(pages['sub']!)!;
        expect(
          PageStorage.of(pages['sub']!),
          same(memory.bucketFor(_pageKeyOf(pages['sub']!))),
        );
        expect(_insideItsPageStorage(pages['sub']!), isTrue);
        // A tab's page that is not a root, the only page of its tab here, has
        // zero too, whatever its place in the stack.
        await goBranch(tester, 2);
        expect(ShellInsets.of(pages['c']!), EdgeInsetsDirectional.zero);
        await goBranch(tester, 1);
        expect(ShellInsets.of(pages['b']!), _footprint, reason: 'a root');
      },
    );

    testWidgets(
      'a root TabPage hands its route\'s secondary animation to the cover above it, and lets go when it goes; another page\'s going leaves it',
      (tester) async {
        final cover = TabRootCover();
        addTearDown(cover.dispose);
        final pages = <String, BuildContext>{};
        final router = _coveredRouter(cover, pages);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        Animation<double>? secondaryOf(String page) =>
            ModalRoute.of(pages[page]!)!.secondaryAnimation;
        final a = secondaryOf('a');
        expect(a, isNotNull);
        expect(cover.animation, same(a), reason: 'the root of the tab on show');
        expect(
          cover.gestures,
          same(_gesturesOf(pages['a']!)),
          reason: 'and its navigator\'s gesture flag',
        );
        expect(a!.isDismissed, isTrue, reason: 'nothing over the root');

        // A page pushed on the tab, which is no root: the root still holds the
        // cover, and its animation is the push's.
        unawaited(router.push('/a/sub'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(cover.animation, same(a));
        expect(a.value, inExclusiveRange(0, 1), reason: 'half way in');
        await tester.pumpAndSettle();
        expect(cover.animation, same(a));
        expect(a.isCompleted, isTrue, reason: 'the root is covered');
        // The pushed page goes: another page's going leaves the cover.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('sub', skipOffstage: false), findsNothing);
        expect(cover.animation, same(a));
        expect(a.isDismissed, isTrue);

        // Another tab's root takes the cover as its tab is built, and the root
        // that went with the old tab, which no longer holds it, leaves it.
        await goBranch(tester, 1);
        expect(find.text('a', skipOffstage: false), findsNothing);
        final b = secondaryOf('b');
        expect(b, isNot(same(a)));
        expect(cover.animation, same(b));
        expect(cover.gestures, same(_gesturesOf(pages['b']!)));

        // The root that holds it goes, with no root after it: it lets go.
        await goBranch(tester, 2);
        expect(find.text('b', skipOffstage: false), findsNothing);
        expect(cover.animation, isNull);
      },
    );

    testWidgets(
      'the cover notifies only when its holder or animation changes: a route\'s status change notifies nothing, and a detach from dispose clears without notifying',
      (tester) async {
        // The cover alone, with two holders and two animations.
        final alone = TabRootCover();
        addTearDown(alone.dispose);
        var heard = 0;
        alone.addListener(() => heard++);
        final first = Object(), second = Object();
        final flag = ValueNotifier<bool>(false),
            other = ValueNotifier<bool>(false);
        addTearDown(flag.dispose);
        addTearDown(other.dispose);
        alone.attach(first, kAlwaysDismissedAnimation, gestures: flag);
        expect((heard, alone.animation), (1, kAlwaysDismissedAnimation));
        expect(alone.gestures, same(flag));
        alone.attach(first, kAlwaysDismissedAnimation, gestures: flag);
        expect(heard, 1, reason: 'the same holder, animation and flag');
        alone.attach(second, kAlwaysDismissedAnimation, gestures: flag);
        expect(heard, 2, reason: 'another holder');
        alone.attach(second, kAlwaysCompleteAnimation, gestures: flag);
        expect((heard, alone.animation), (3, kAlwaysCompleteAnimation));
        alone.attach(second, kAlwaysCompleteAnimation, gestures: other);
        expect((heard, alone.gestures), (4, other), reason: 'another flag');
        alone.detach(first);
        expect(
          (heard, alone.animation, alone.gestures),
          (4, kAlwaysCompleteAnimation, other),
          reason: 'a page that does not hold it',
        );
        alone.detach(second);
        expect(
          (heard, alone.animation, alone.gestures),
          (4, null, null),
          reason: 'cleared, unsaid',
        );

        // Over a router: the root's route changes its status as a page is
        // pushed over it and popped, and its TabPage looks again each time.
        final cover = TabRootCover();
        addTearDown(cover.dispose);
        final pages = <String, BuildContext>{};
        final router = _coveredRouter(cover, pages);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        final root = ModalRoute.of(pages['a']!)!;
        expect(cover.animation, same(root.secondaryAnimation));
        var changes = 0;
        cover.addListener(() => changes++);
        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        expect(root.isCurrent, isFalse, reason: 'the root\'s status changed');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(root.isCurrent, isTrue, reason: 'and changed back');
        expect(changes, 0, reason: 'a status change says nothing');
        // Another root takes it: said once.
        await goBranch(tester, 1);
        expect(changes, 1);
        // The holder goes, as its tab is left: cleared, and nothing said.
        await goBranch(tester, 2);
        expect(cover.animation, isNull);
        expect(changes, 1, reason: 'a detach from dispose says nothing');
      },
    );

    // Plan 3E (Task 3E-9b; Ruling 3E-5, M10): a root page notes its key for
    // its branch as it is built, so the shell finds a tab's root while the
    // tab is not showing, as it forgets Home's when Home's feed drops.
    testWidgets(
      'a root page notes its key for its branch, and rootKeyOf gives it; a pushed page notes nothing',
      (tester) async {
        final cover = TabRootCover();
        addTearDown(cover.dispose);
        final pages = <String, BuildContext>{};
        final router = _coveredRouter(cover, pages);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        final memory = TabMemory.maybeOf(pages['a']!)!;
        final a = _pageKeyOf(pages['a']!);
        expect(memory.rootKeyOf(0), a, reason: "branch 0's root, as built");
        expect(memory.rootKeyOf(1), isNull, reason: 'branch 1 not built yet');

        unawaited(router.push('/a/sub'));
        await tester.pumpAndSettle();
        expect(_pageKeyOf(pages['sub']!), isNot(a), reason: 'a key of its own');
        expect(memory.rootKeyOf(0), a, reason: 'a pushed page notes nothing');

        await goBranch(tester, 1);
        final b = _pageKeyOf(pages['b']!);
        expect(memory.rootKeyOf(1), b);
        expect(
          memory.rootKeyOf(0),
          a,
          reason: 'known while its branch is not current, its page unmounted',
        );
        // `/c`'s one page is no root: it notes nothing for its branch.
        await goBranch(tester, 2);
        expect(memory.rootKeyOf(2), isNull);

        // Forgetting a page leaves its note; a later note takes its place.
        memory.forget(a);
        expect(memory.rootKeyOf(0), a);
        memory.noteRoot(0, const ValueKey<String>('/a/again'));
        expect(memory.rootKeyOf(0), const ValueKey<String>('/a/again'));
        expect(memory.rootKeyOf(1), b, reason: "another branch's stays");
      },
    );

    // A page's root is fixed by its route, but a TabPage rebuilt with another
    // one follows it: one that stops being a root lets go of the cover, and
    // one that becomes a root takes it.
    testWidgets(
      'a TabPage that stops being a root lets go of the cover, and one that becomes one takes it',
      (tester) async {
        final cover = TabRootCover();
        addTearDown(cover.dispose);
        final root = ValueNotifier<bool>(true);
        addTearDown(root.dispose);
        late BuildContext page;
        final router = GoRouter(
          initialLocation: '/a',
          routes: [
            StatefulShellRoute(
              navigatorContainerBuilder: (c, shell, children) =>
                  CurrentTabContainer(
                    navigationShell: shell,
                    children: children,
                  ),
              builder: (c, s, shell) =>
                  TabRootCoverScope(cover: cover, child: shell),
              branches: [
                shellTab(
                  '/a',
                  (s) => ValueListenableBuilder<bool>(
                    valueListenable: root,
                    builder: (_, isRoot, child) => TabPage(
                      pageKey: s.pageKey,
                      root: isRoot,
                      child: child!,
                    ),
                    child: Builder(
                      builder: (c) {
                        page = c;
                        return const Text('a');
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        final animation = ModalRoute.of(page)!.secondaryAnimation;
        expect(cover.animation, same(animation));
        root.value = false;
        await tester.pump();
        expect(cover.animation, isNull, reason: 'no longer a root');
        expect(ShellInsets.of(page), EdgeInsetsDirectional.zero);
        root.value = true;
        await tester.pump();
        expect(cover.animation, same(animation), reason: 'a root again');
      },
    );

    // Plan 3F's final review, lens C's finding 2: a root's screen is keyed by
    // the bucket its page held as it was mounted or last forgotten, and not by
    // the one each build is given. Else a root whose bucket the limit let go
    // would build its screen afresh at its next build, at its top.
    testWidgets(
      'a mounted root whose bucket the limit let go takes a new one as it is built again, and keeps its screen where it was',
      (tester) async {
        _leaves.clear();
        final router = shellRouter([
          shellTab(
            '/a',
            (s) =>
                TabPage(pageKey: s.pageKey, root: true, child: const _Leaf()),
          ),
        ]);
        addTearDown(router.dispose);
        await pumpNfRouter(tester, (_) => router);
        final screen = _leaves.single;
        screen.controller.jumpTo(300);
        await tester.pump();
        final bucket = PageStorage.of(screen.context);

        // 32 other pages, the limit's worth: the root's is the least recently
        // used, so the last of them pushes it out.
        final memory = TabMemory.maybeOf(screen.context)!;
        for (var i = 0; i < 32; i++) {
          memory.bucketFor(ValueKey('page $i'));
        }
        tester.element(find.byType(TabPage)).markNeedsBuild();
        await tester.pump();

        expect(_leaves, [same(screen)], reason: 'no screen made anew');
        expect(screen.mounted, isTrue);
        expect(
          PageStorage.of(screen.context),
          isNot(same(bucket)),
          reason: 'its bucket was let go, and it took a new one',
        );
        expect(screen.controller.offset, 300, reason: 'where it was');
      },
    );
  });
}

/// The footprint the shell of [_coveredRouter] publishes.
const _footprint = EdgeInsetsDirectional.only(bottom: 68);

/// A grid's list as the kept lists hold it: ten items numbered from [from].
KeptList _keptList({required int from}) => KeptList(
  target: const ProviderSectionGrid('home-providers', 'trending'),
  items: gridItems(10, from: from),
  pages: 1,
  more: true,
  fetchedAt: DateTime(2026, 11, 27, 10),
);

/// The page key of the page that [context] is in.
LocalKey _pageKeyOf(BuildContext context) =>
    FocusMemory.routeKeyOf(context) as LocalKey;

/// The gesture flag of the navigator that holds the page [context] is in.
ValueListenable<bool> _gesturesOf(BuildContext context) =>
    ModalRoute.of(context)!.navigator!.userGestureInProgressNotifier;

/// Whether the nearest `ShellInsets` above [context] lies inside the
/// `PageStorage` of the `TabPage` that [context] is in: met on the way up
/// from the insets before the `TabPage`.
bool _insideItsPageStorage(BuildContext context) {
  final insets = context.getElementForInheritedWidgetOfExactType<ShellInsets>();
  if (insets == null) return false;
  var inside = false;
  insets.visitAncestorElements((element) {
    if (element.widget is PageStorage) inside = true;
    return !inside && element.widget is! TabPage;
  });
  return inside;
}

/// Three tabs under a shell that publishes [_footprint] and puts [cover] round
/// its tabs, as `AppShell` does round its content: `/a`, a root, with a page
/// `/a/sub` to push on it; `/b`, a root; and `/c`, whose one page is not a
/// root. Each page is a TabPage, and [pages] gets a context inside it, by its
/// label, each time it is built.
GoRouter _coveredRouter(TabRootCover cover, Map<String, BuildContext> pages) {
  Widget page(GoRouterState state, String label, {bool root = false}) =>
      TabPage(
        pageKey: state.pageKey,
        root: root,
        child: Builder(
          builder: (c) {
            pages[label] = c;
            return Text(label);
          },
        ),
      );
  return GoRouter(
    initialLocation: '/a',
    routes: [
      StatefulShellRoute(
        navigatorContainerBuilder: (c, shell, children) =>
            CurrentTabContainer(navigationShell: shell, children: children),
        builder: (c, s, shell) => ShellInsets(
          insets: _footprint,
          child: TabRootCoverScope(cover: cover, child: shell),
        ),
        branches: [
          shellTab(
            '/a',
            (s) => page(s, 'a', root: true),
            routes: [GoRoute(path: 'sub', builder: (c, s) => page(s, 'sub'))],
          ),
          shellTab('/b', (s) => page(s, 'b', root: true)),
          shellTab('/c', (s) => page(s, 'c')),
        ],
      ),
    ],
  );
}

/// The States of the [_Leaf]s that are made, in the order they are made.
final _leaves = <_LeafState>[];

/// A long list that remembers its offset under a [PageStorageKey], and lets the
/// test move and read it.
class _Leaf extends StatefulWidget {
  const _Leaf();

  @override
  State<_Leaf> createState() => _LeafState();
}

class _LeafState extends State<_Leaf> {
  final ScrollController controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _leaves.add(this);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    key: const PageStorageKey<String>('list'),
    controller: controller,
    children: [
      for (var i = 0; i < 40; i++) SizedBox(height: 100, child: Text('row $i')),
    ],
  );
}

/// Tabs `/a`, with a page `/a/sub` to push on it, and `/b`. [onSub] gets the
/// page key and a context inside the page each time `/a/sub` is built.
GoRouter _subRouter(
  void Function(LocalKey key, BuildContext page) onSub, {
  String initialLocation = '/a',
}) => shellRouter([
  shellTab(
    '/a',
    (s) => TabPage(pageKey: s.pageKey, child: const Text('a')),
    routes: [
      GoRoute(
        path: 'sub',
        builder: (c, s) => TabPage(
          pageKey: s.pageKey,
          child: Builder(
            builder: (c) {
              onSub(s.pageKey, c);
              return const Text('sub');
            },
          ),
        ),
      ),
    ],
  ),
  shellTab('/b', (_) => const Text('b')),
], initialLocation: initialLocation);
