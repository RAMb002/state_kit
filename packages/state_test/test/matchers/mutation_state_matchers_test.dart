import 'dart:async';

import 'package:mutations/mutations.dart';
import 'package:state_test/state_test.dart';
import 'package:test/test.dart';

/// The state of a mutation after running [operation].
Future<MutationState<T>> _stateAfter<T>(
  Future<T> Function() operation, {
  bool wait = true,
}) async {
  final Mutation<T> mutation = Mutation<T>();
  addTearDown(mutation.dispose);
  final Future<MutationResult<T>> result = mutation.run(operation);
  if (wait) await result;
  return mutation.state;
}

void main() {
  late Map<String, MutationState<Object?>> states;

  setUp(() async {
    states = <String, MutationState<Object?>>{
      'idle': Mutation<int>().state,
      'loading': await _stateAfter<int>(
        () => Completer<int>().future,
        wait: false,
      ),
      'success': await _stateAfter<int>(() async => 1),
      'error': await _stateAfter<int>(() async => throw StateError('offline')),
    };
  });

  final Map<String, Matcher> matchers = <String, Matcher>{
    'idle': isMutationIdle(),
    'loading': isMutationLoading(),
    'success': isMutationSuccess(),
    'error': isMutationError(),
  };

  for (final MapEntry<String, Matcher> matcher in matchers.entries) {
    test('the ${matcher.key} matcher matches only its own state', () {
      for (final MapEntry<String, MutationState<Object?>> state
          in states.entries) {
        expect(
          state.value,
          state.key == matcher.key ? matcher.value : isNot(matcher.value),
          reason: state.key,
        );
      }
      expect(null, isNot(matcher.value));
    });
  }

  group('isMutationSuccess', () {
    test('compares lists by their content', () async {
      final MutationState<List<int>> state = await _stateAfter<List<int>>(
        () async => <int>[1, 2],
      );

      expect(state, isMutationSuccess([1, 2]));
      expect(state, isMutationSuccess(hasLength(2)));
      expect(state, isNot(isMutationSuccess([2, 1])));
    });

    test('tells null from any data', () async {
      expect(
        await _stateAfter<int?>(() async => null),
        allOf(isMutationSuccess(), isMutationSuccess(null)),
      );
      expect(
        await _stateAfter<int?>(() async => 1),
        isNot(isMutationSuccess(null)),
      );
    });
  });

  group('isMutationError', () {
    test('compares the error with a value or a matcher', () async {
      final MutationState<int> state = await _stateAfter<int>(
        () async => throw 'offline',
      );

      expect(state, isMutationError('offline'));
      expect(state, isMutationError(startsWith('off')));
      expect(state, isNot(isMutationError('slow')));
      expect(states['error'], isMutationError(isStateError));
      expect(states['error'], isNot(isMutationError(isFormatException)));
    });

    test('can check the message', () async {
      configureMutations(
        errorInfoMapper: (error, stackTrace) =>
            const ErrorInfo(message: 'Try again'),
      );
      addTearDown(resetMutationsForTesting);
      final MutationState<int> state = await _stateAfter<int>(
        () async => throw 'offline',
      );

      expect(
        state,
        isMutationError().having(
          (state) => state.message,
          'message',
          'Try again',
        ),
      );
      expect(
        state,
        isNot(
          isMutationError().having(
            (state) => state.message,
            'message',
            'offline',
          ),
        ),
      );
    });
  });
}
