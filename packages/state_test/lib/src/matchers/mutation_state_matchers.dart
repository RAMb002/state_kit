import 'package:matcher/matcher.dart';
import 'package:mutations/mutations.dart';

/// Matches a [MutationIdle].
TypeMatcher<MutationIdle<Object?>> isMutationIdle() {
  return isA<MutationIdle<Object?>>();
}

/// Matches a [MutationLoading].
TypeMatcher<MutationLoading<Object?>> isMutationLoading() {
  return isA<MutationLoading<Object?>>();
}

/// Matches a [MutationSuccess] with [data], which can be a value or a matcher.
///
/// Lists, sets, and maps are compared by their content. Without [data], it
/// matches any [MutationSuccess].
///
/// ```dart
/// isMutationSuccess('Lamp')
/// ```
TypeMatcher<MutationSuccess<Object?>> isMutationSuccess([
  Object? data = anything,
]) {
  return isA<MutationSuccess<Object?>>().having(
    (state) => state.data,
    'data',
    data,
  );
}

/// Matches a [MutationError] with [error], which can be a value or a matcher.
///
/// Without [error], it matches any [MutationError]. Add `having` to check its
/// message:
///
/// ```dart
/// isMutationError(isA<OfflineException>())
/// isMutationError().having((state) => state.message, 'message', 'Try again')
/// ```
TypeMatcher<MutationError<Object?>> isMutationError([
  Object? error = anything,
]) {
  return isA<MutationError<Object?>>().having(
    (state) => state.error,
    'error',
    error,
  );
}
