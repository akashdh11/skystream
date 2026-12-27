import 'package:flutter_test/flutter_test.dart';
import 'package:sky_extensions/sky_extensions.dart';

void main() {
  test(
    'cancelling a parent cancels its children, made before or after',
    () async {
      final parent = CallScope();
      final before = CallScope(parent: parent);
      parent.cancel();
      final after = CallScope(parent: parent);
      expect(before.isCancelled, isTrue);
      expect(after.isCancelled, isTrue);
      await expectLater(before.whenCancelled, completes);
      await expectLater(after.whenCancelled, completes);
    },
  );

  test('cancelling a child leaves its parent and its siblings', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    final b = CallScope(parent: parent);
    a.cancel();
    expect(parent.isCancelled, isFalse);
    expect(b.isCancelled, isFalse);
  });

  test('a second cancel changes nothing', () {
    final scope = CallScope()..cancel();
    expect(() => scope.cancel(), returnsNormally);
    expect(scope.isCancelled, isTrue);
  });

  test('a grandchild is cancelled through its grandparent', () {
    final grand = CallScope();
    final child = CallScope(parent: grand);
    final grandchild = CallScope(parent: child);
    grand.cancel();
    expect(grandchild.isCancelled, isTrue);
  });

  test('cancelling a child and then the parent leaves the child cancelled', () {
    final parent = CallScope();
    final child = CallScope(parent: parent);
    child.cancel();
    expect(() => parent.cancel(), returnsNormally);
    expect(child.isCancelled, isTrue);
  });

  test('whenCancelled completes for a scope cancelled directly', () async {
    final scope = CallScope();
    final done = expectLater(scope.whenCancelled, completes);
    scope.cancel();
    await done;
  });

  test('a detached child is not cancelled when its parent is', () {
    final parent = CallScope();
    final child = CallScope(parent: parent);
    child.detach();
    parent.cancel();
    expect(child.isCancelled, isFalse);
    child.cancel();
    expect(child.isCancelled, isTrue);
  });

  test('detaching leaves the parent\'s other children cancellable', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    final b = CallScope(parent: parent);
    a.detach();
    parent.cancel();
    expect(b.isCancelled, isTrue);
    expect(a.isCancelled, isFalse);
  });

  test('the parent no longer holds a detached child', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    CallScope(parent: parent);
    expect(parent.debugChildCount, 2);
    a.detach();
    expect(parent.debugChildCount, 1);
  });

  test('a second detach, or one without a parent, does nothing', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    final b = CallScope(parent: parent);
    a.detach();
    expect(() => a.detach(), returnsNormally);
    expect(() => CallScope().detach(), returnsNormally);
    expect(parent.debugChildCount, 1);
    parent.cancel();
    expect(b.isCancelled, isTrue);
  });

  test('a cancelled scope lets go of its children', () {
    final parent = CallScope();
    CallScope(parent: parent);
    parent.cancel();
    expect(parent.debugChildCount, 0);
    CallScope(parent: parent);
    expect(parent.debugChildCount, 0);
  });

  test('a child cancelled directly leaves its parent\'s children', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    CallScope(parent: parent);
    a.cancel();
    expect(parent.debugChildCount, 1);
  });

  test('detach after cancel does nothing and throws nothing', () {
    final parent = CallScope();
    final a = CallScope(parent: parent);
    final b = CallScope(parent: parent);
    a.cancel();
    expect(() => a.detach(), returnsNormally);
    expect(parent.debugChildCount, 1);
    parent.cancel();
    expect(b.isCancelled, isTrue);
  });

  test('cancelling a parent cancels every one of several children', () {
    final parent = CallScope();
    final kids = [for (var i = 0; i < 5; i++) CallScope(parent: parent)];
    parent.cancel();
    expect(kids.every((k) => k.isCancelled), isTrue);
    expect(parent.debugChildCount, 0);
  });
}
