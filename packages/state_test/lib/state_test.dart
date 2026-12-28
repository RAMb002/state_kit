/// Short, readable tests for notifiers, Cubits, and mutations.
///
/// - `testStates` creates an object, uses it, and compares its states with
///   the expected ones.
/// - `recordStates` records the states of any source in a normal test.
/// - Matchers such as `isAsyncData` and `isMutationError` compare states by
///   their content.
library;

export 'src/matchers/async_state_matchers.dart';
export 'src/matchers/mutation_state_matchers.dart';
export 'src/record_states.dart';
export 'src/test_states.dart';
