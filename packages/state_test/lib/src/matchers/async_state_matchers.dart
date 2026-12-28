import 'package:async_state/async_state.dart';
import 'package:matcher/matcher.dart';

/// Matches an [AsyncInitial].
TypeMatcher<AsyncInitial<Object?>> isAsyncInitial() {
  return isA<AsyncInitial<Object?>>();
}

/// Matches an [AsyncLoading].
///
/// Add `having` to check its message or progress:
///
/// ```dart
/// isAsyncLoading().having((state) => state.message, 'message', 'Uploading')
/// ```
TypeMatcher<AsyncLoading<Object?>> isAsyncLoading() {
  return isA<AsyncLoading<Object?>>();
}

/// Matches an [AsyncData] with [data], which can be a value or a matcher.
///
/// Lists, sets, and maps are compared by their content. Without [data], it
/// matches any [AsyncData].
///
/// ```dart
/// isAsyncData(['Lamp', 'Chair'])
/// isAsyncData(hasLength(2))
/// ```
TypeMatcher<AsyncData<Object?>> isAsyncData([Object? data = anything]) {
  return isA<AsyncData<Object?>>().having((state) => state.data, 'data', data);
}

/// Matches an [AsyncError] with [error], which can be a value or a matcher.
///
/// Without [error], it matches any [AsyncError]. Add `having` to check its
/// message:
///
/// ```dart
/// isAsyncError(isA<OfflineException>())
/// isAsyncError().having((state) => state.message, 'message', 'No connection')
/// ```
TypeMatcher<AsyncError<Object?>> isAsyncError([Object? error = anything]) {
  return isA<AsyncError<Object?>>().having(
    (state) => state.error,
    'error',
    error,
  );
}
