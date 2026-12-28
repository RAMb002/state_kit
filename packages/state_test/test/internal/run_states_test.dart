import 'dart:async';

import 'package:state_test/src/internal/run_states.dart';
import 'package:test/test.dart';

import '../support/fake_sources.dart';

void main() {
  test('runs the steps in order, and waits for each of them', () async {
    final List<String> steps = <String>[];
    Future<void> step(String name) async {
      steps.add('$name starts');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      steps.add('$name ends');
    }

    await runStates<CounterForm>(
      build: () {
        steps.add('build');
        return CounterForm();
      },
      setUp: (form) => step('setUp'),
      source: (form) {
        steps.add('source');
        return form.first;
      },
      act: (form) => step('act'),
      expect: () {
        steps.add('expect');
        return <Object?>[];
      },
      verify: (form) => step('verify'),
    );

    expect(steps, <String>[
      'build',
      'setUp starts',
      'setUp ends',
      'source',
      'act starts',
      'act ends',
      'expect',
      'verify starts',
      'verify ends',
    ]);
  });

  test('leaves out the first state and the states of setUp', () async {
    await runStates<Counter>(
      build: () => Counter(5),
      setUp: (counter) => counter.state = 10,
      act: (counter) => counter.increment(),
      expect: () => <Object?>[11],
    );
  });

  test('follows the source inside the object, not the object', () async {
    await runStates<CounterForm>(
      build: CounterForm.new,
      source: (form) => form.second,
      act: (form) {
        form.first.state = 1;
        form.second.state = 2;
      },
      expect: () => <Object?>[2],
    );
  });

  test('explains what to do for an object without a state', () async {
    await expectLater(
      runStates<CounterForm>(build: CounterForm.new, expect: () => <Object?>[]),
      throwsA(
        isArgumentError.having(
          (error) => error.message,
          'message',
          allOf(contains('CounterForm'), contains('Pass "source"')),
        ),
      ),
    );
  });

  group('compares the states', () {
    Future<void> expectStates(List<Object?> expected) {
      return runStates<Counter>(
        build: Counter.new,
        act: (counter) {
          counter.increment();
          counter.increment();
        },
        expect: () => expected,
      );
    }

    test('with values and matchers', () async {
      await expectStates(<Object?>[1, greaterThan(1)]);
    });

    test('and fails for any difference', () async {
      final Map<String, List<Object?>> wrong = <String, List<Object?>>{
        'another state': <Object?>[1, 3],
        'another order': <Object?>[2, 1],
        'a state too few': <Object?>[1],
        'a state too many': <Object?>[1, 2, 3],
        'no states': <Object?>[],
      };
      for (final MapEntry<String, List<Object?>> entry in wrong.entries) {
        await expectLater(
          expectStates(entry.value),
          throwsA(isA<TestFailure>()),
          reason: entry.key,
        );
      }
    });
  });

  group('wait', () {
    Future<void> incrementLater({Duration? wait, required int count}) {
      return runStates<Counter>(
        build: Counter.new,
        act: (counter) {
          Timer(const Duration(milliseconds: 30), counter.increment);
        },
        wait: wait,
        expect: () => List<Object?>.filled(count, 1),
      );
    }

    test('gives delayed work time to finish', () async {
      await incrementLater(wait: const Duration(milliseconds: 80), count: 1);
    });

    test('is not needed for work that is already done', () async {
      await incrementLater(count: 0);
    });
  });

  group('throws', () {
    Future<void> runAct(
      FutureOr<void> Function(Counter counter)? act, {
      Object? throws,
    }) {
      return runStates<Counter>(
        build: Counter.new,
        act: act,
        throws: throws,
        expect: () => <Object?>[1],
      );
    }

    void fail(Counter counter) {
      counter.increment();
      throw const FormatException('broken');
    }

    Future<void> failLater(Counter counter) async {
      await Future<void>.delayed(Duration.zero);
      fail(counter);
    }

    test('accepts the error of act', () async {
      await runAct(fail, throws: isFormatException);
      await runAct(failLater, throws: isFormatException);
    });

    test('fails for another error', () async {
      await expectLater(
        runAct(fail, throws: isStateError),
        throwsA(isA<TestFailure>()),
      );
    });

    test('fails when act does not fail', () async {
      await expectLater(
        runAct((counter) => counter.increment(), throws: isFormatException),
        throwsA(isA<TestFailure>()),
      );
      await expectLater(
        runAct(null, throws: isFormatException),
        throwsA(isA<TestFailure>()),
      );
    });

    test('still compares the states', () async {
      await expectLater(
        runAct((counter) => throw StateError('early'), throws: isStateError),
        throwsA(isA<TestFailure>()),
      );
    });

    test('is needed for act to fail', () async {
      await expectLater(runAct(fail), throwsFormatException);
      await expectLater(runAct(failLater), throwsFormatException);
    });
  });

  group('a failed step stops the test:', () {
    test('setUp', () async {
      await expectLater(
        runStates<Counter>(
          build: Counter.new,
          setUp: (counter) async => throw StateError('setUp'),
          act: (counter) => fail('act must not run'),
          expect: () => <Object?>[],
        ),
        throwsStateError,
      );
    });

    test('expect', () async {
      await expectLater(
        runStates<Counter>(
          build: Counter.new,
          expect: () => <Object?>[1],
          verify: (counter) => throw StateError('verify must not run'),
        ),
        throwsA(isA<TestFailure>()),
      );
    });

    test('verify', () async {
      await expectLater(
        runStates<Counter>(
          build: Counter.new,
          expect: () => <Object?>[],
          verify: (counter) async => expect(counter.state, 1),
        ),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  group('disposes the object when the test ends', () {
    late Counter counter;

    // Runs after the disposal, because it was registered before it.
    void expectDisposed() {
      counter = Counter();
      addTearDown(() {
        expect(counter.disposeCount, 1);
        expect(counter.listenerCount, 0);
      });
    }

    test('after a success', () async {
      expectDisposed();

      await runStates<Counter>(
        build: () => counter,
        act: (counter) => counter.increment(),
        expect: () => <Object?>[1],
        verify: (counter) => expect(counter.disposeCount, 0),
      );
    });

    test('after wrong states', () async {
      expectDisposed();

      await expectLater(
        runStates<Counter>(build: () => counter, expect: () => <Object?>[1]),
        throwsA(isA<TestFailure>()),
      );
    });

    test('after a failed setUp', () async {
      expectDisposed();

      await expectLater(
        runStates<Counter>(
          build: () => counter,
          setUp: (counter) => throw StateError('setUp'),
          expect: () => <Object?>[],
        ),
        throwsStateError,
      );
    });

    test('and not only the source inside it', () async {
      final CounterForm form = CounterForm();
      addTearDown(() {
        expect(form.isDisposed, isTrue);
        expect(form.first.disposeCount, 0);
        expect(form.first.listenerCount, 0);
      });

      await runStates<CounterForm>(
        build: () => form,
        source: (form) => form.first,
        expect: () => <Object?>[],
      );
    });

    test('and waits until it is closed', () async {
      final StreamCounter counter = StreamCounter();
      addTearDown(() => expect(counter.isClosed, isTrue));

      await runStates<StreamCounter>(
        build: () => counter,
        expect: () => <Object?>[],
      );
    });
  });
}
