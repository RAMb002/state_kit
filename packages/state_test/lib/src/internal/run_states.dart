import 'dart:async';

import 'package:matcher/expect.dart' as matcher;
import 'package:state_core/state_core.dart';
import 'package:state_test/src/internal/dispose_object.dart';
import 'package:state_test/src/record_states.dart';
import 'package:test_api/scaffolding.dart';

/// Runs the steps of `testStates` inside the current test.
Future<void> runStates<T extends Object>({
  required T Function() build,
  FutureOr<void> Function(T object)? setUp,
  StateSource<Object?> Function(T object)? source,
  FutureOr<void> Function(T object)? act,
  Object? throws,
  Duration? wait,
  required List<Object?> Function() expect,
  FutureOr<void> Function(T object)? verify,
}) async {
  final T object = build();
  addTearDown(() => disposeObject(object));
  await setUp?.call(object);

  final List<Object?> states = recordStates<Object?>(
    source == null ? _asSource(object) : source(object),
  );
  Future<void> runAct() async => await act?.call(object);
  if (throws == null) {
    await runAct();
  } else {
    await matcher.expectLater(runAct(), matcher.throwsA(throws));
  }
  if (wait != null) await Future<void>.delayed(wait);
  await pumpEventQueue();

  matcher.expect(states, expect());
  await verify?.call(object);
}

StateSource<Object?> _asSource(Object object) {
  if (object is StateSource<Object?>) return object;

  throw ArgumentError(
    'testStates cannot follow a ${object.runtimeType}, because it is not a '
    'StateSource. Pass "source" to follow something inside it, such as '
    'source: (object) => object.saveMutation.',
  );
}
