import 'dart:async';

import 'package:meta/meta.dart';
import 'package:state_core/state_core.dart';
import 'package:state_test/src/internal/run_states.dart';
import 'package:test_api/scaffolding.dart' as test;

/// Tests which states an object goes through.
///
/// ```dart
/// testStates(
///   'rebuild shows loading, then the products',
///   build: () => ProductsNotifier(FakeRepository()),
///   setUp: (notifier) => notifier.ensureLoaded(),
///   act: (notifier) => notifier.rebuild(),
///   expect: () => [
///     isAsyncLoading(),
///     isAsyncData(['Lamp', 'Chair']),
///   ],
/// );
/// ```
///
/// The steps run in this order:
///
/// 1. [build] creates the object, such as a notifier, a Cubit, or a mutation.
/// 2. [setUp] prepares it. Its states are not part of the test.
/// 3. [act] uses it. When [act] is meant to fail, pass the error as [throws],
///    which can be a value or a matcher.
/// 4. [wait] gives delayed work, such as a debounced search, time to finish.
/// 5. [expect] returns the expected states, as values or matchers. The state
///    before [act] is not one of them.
/// 6. [verify] checks anything else, such as the calls of a repository.
///
/// The object is disposed or closed when the test ends.
///
/// The test follows the states of the object itself. Pass [source] to follow
/// something inside it instead, such as a mutation:
///
/// ```dart
/// testStates(
///   'shows an error when saving fails',
///   build: () => ProductNotifier(OfflineRepository()),
///   source: (notifier) => notifier.saveProduct,
///   act: (notifier) => notifier.save('Lamp'),
///   expect: () => [
///     isMutationLoading(),
///     isMutationError(isA<OfflineException>()),
///   ],
/// );
/// ```
@isTest
void testStates<T extends Object>(
  String description, {
  required T Function() build,
  FutureOr<void> Function(T object)? setUp,
  StateSource<Object?> Function(T object)? source,
  FutureOr<void> Function(T object)? act,
  Object? throws,
  Duration? wait,
  required List<Object?> Function() expect,
  FutureOr<void> Function(T object)? verify,
}) {
  test.test(description, () {
    return runStates<T>(
      build: build,
      setUp: setUp,
      source: source,
      act: act,
      throws: throws,
      wait: wait,
      expect: expect,
      verify: verify,
    );
  });
}
