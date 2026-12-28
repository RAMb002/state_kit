import 'package:async_state/async_state.dart';
import 'package:state_test/state_test.dart';
import 'package:test/test.dart';

void main() {
  final Map<String, AsyncState<Object?>> states = <String, AsyncState<Object?>>{
    'initial': const AsyncInitial<int>(),
    'loading': const AsyncLoading<int>(),
    'data': const AsyncData<int>(1),
    'error': AsyncError<int>(StateError('offline'), StackTrace.empty),
  };
  final Map<String, Matcher> matchers = <String, Matcher>{
    'initial': isAsyncInitial(),
    'loading': isAsyncLoading(),
    'data': isAsyncData(),
    'error': isAsyncError(),
  };

  for (final MapEntry<String, Matcher> matcher in matchers.entries) {
    test('the ${matcher.key} matcher matches only its own state', () {
      for (final MapEntry<String, AsyncState<Object?>> state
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

  group('isAsyncLoading', () {
    test('can check the message and the progress', () {
      const AsyncLoading<int> state = AsyncLoading<int>('Uploading', 0.5);

      expect(
        state,
        isAsyncLoading()
            .having((state) => state.message, 'message', 'Uploading')
            .having((state) => state.progress, 'progress', 0.5),
      );
      expect(
        state,
        isNot(
          isAsyncLoading().having((state) => state.message, 'message', isNull),
        ),
      );
    });
  });

  group('isAsyncData', () {
    test('compares values', () {
      expect(const AsyncData<int>(1), isAsyncData(1));
      expect(const AsyncData<int>(1), isNot(isAsyncData(2)));
    });

    test('compares lists, sets, and maps by their content', () {
      expect(AsyncData<List<int>>(<int>[1, 2]), isAsyncData([1, 2]));
      expect(AsyncData<List<int>>(<int>[1, 2]), isNot(isAsyncData([2, 1])));
      expect(AsyncData<Set<int>>(<int>{1, 2}), isAsyncData({2, 1}));
      expect(
        AsyncData<Map<String, List<int>>>(<String, List<int>>{
          'a': <int>[1],
        }),
        isAsyncData({
          'a': [1],
        }),
      );
    });

    test('accepts a matcher', () {
      expect(AsyncData<List<int>>(<int>[1, 2]), isAsyncData(hasLength(2)));
      expect(
        AsyncData<List<int>>(<int>[1, 2]),
        isNot(isAsyncData(hasLength(3))),
      );
    });

    test('tells null from any data', () {
      expect(const AsyncData<int?>(null), isAsyncData());
      expect(const AsyncData<int?>(null), isAsyncData(null));
      expect(const AsyncData<int?>(1), isNot(isAsyncData(null)));
    });

    test('says what is different', () {
      expect(
        () => expect(
          AsyncData<List<String>>(<String>['Lamp', 'Chair']),
          isAsyncData(['Lamp', 'Table']),
        ),
        throwsA(
          isA<TestFailure>().having(
            (failure) => failure.message,
            'message',
            contains("'Chair' instead of 'Table'"),
          ),
        ),
      );
    });
  });

  group('isAsyncError', () {
    final AsyncError<int> state = AsyncError<int>(
      const FormatException('broken'),
      StackTrace.current,
      errorInfo: const ErrorInfo(message: 'Try again'),
    );

    test('compares the error with a value or a matcher', () {
      expect(state, isAsyncError(isFormatException));
      expect(state, isNot(isAsyncError(isStateError)));
      expect(
        AsyncError<int>('offline', StackTrace.current),
        isAsyncError('offline'),
      );
      expect(
        AsyncError<int>('offline', StackTrace.current),
        isNot(isAsyncError('slow')),
      );
    });

    test('can check the message', () {
      expect(
        state,
        isAsyncError().having((state) => state.message, 'message', 'Try again'),
      );
      expect(
        state,
        isNot(
          isAsyncError().having((state) => state.message, 'message', 'Broken'),
        ),
      );
    });
  });
}
