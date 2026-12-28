import 'package:async_state/async_state.dart';
import 'package:mutations/mutations.dart';
import 'package:state_test/state_test.dart';
import 'package:test/test.dart';

import 'support/fake_sources.dart';

/// `testStates` declares these tests, like a user does. The failures and the
/// order of the steps are covered in `internal/run_states_test.dart`.
void main() {
  late Counter disposed;

  testStates(
    'compares the states of the object',
    build: Counter.new,
    act: (counter) {
      counter.increment();
      counter.increment();
    },
    expect: () => [1, 2],
    verify: (counter) => disposed = counter,
  );

  test('disposed the object after the test', () {
    expect(disposed.disposeCount, 1);
    expect(disposed.listenerCount, 0);
  });

  testStates(
    'passes every option on',
    build: CounterForm.new,
    setUp: (form) => form.second.state = 10,
    source: (form) => form.second,
    act: (form) {
      form.first.increment();
      form.second.increment();
      Future<void>.delayed(
        const Duration(milliseconds: 20),
        form.second.increment,
      );
      throw const FormatException('after a change');
    },
    throws: isFormatException,
    wait: const Duration(milliseconds: 60),
    expect: () => [11, 12],
    verify: (form) => expect(form.first.state, 1),
  );

  testStates(
    'follows a mutation',
    build: Mutation<String>.new,
    act: (save) => save.run(() async => 'Lamp'),
    expect: () => [isMutationLoading(), isMutationSuccess('Lamp')],
  );

  testStates(
    'follows a source that notifies later',
    build: StreamCounter.new,
    act: (counter) => counter.increment(),
    expect: () => [1],
  );

  testStates(
    'needs no action when the object works on its own',
    build: () {
      final _Products products = _Products();
      products.load();
      return products;
    },
    expect: () => [
      isAsyncData(['Lamp', 'Chair']),
    ],
  );
}

/// Loads its data without waiting for a call, like a `FutureNotifier`.
class _Products implements StateSource<AsyncState<List<String>>> {
  final List<StateSourceListener<AsyncState<List<String>>>> _listeners = [];

  @override
  AsyncState<List<String>> state = const AsyncLoading();

  Future<void> load() async {
    await Future<void>.delayed(Duration.zero);
    state = AsyncData(['Lamp', 'Chair']);
    for (final listener in _listeners) {
      listener(state);
    }
  }

  @override
  StateSubscription subscribe(
    StateSourceListener<AsyncState<List<String>>> listener,
  ) {
    _listeners.add(listener);
    return StateSubscription(() => _listeners.remove(listener));
  }
}
