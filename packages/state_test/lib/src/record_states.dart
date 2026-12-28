import 'package:state_core/state_core.dart';
import 'package:test_api/scaffolding.dart';

/// Returns a list that receives every new state of [source] until the test
/// ends.
///
/// Use it in a normal test when `testStates` does not fit, for example to
/// follow two sources at once:
///
/// ```dart
/// final List<AsyncState<List<Product>>> states = recordStates(notifier);
///
/// await notifier.rebuild();
///
/// expect(states, [isAsyncLoading(), isAsyncData(products)]);
/// ```
///
/// The current state is not included. Clear the list to ignore the states
/// recorded so far.
List<T> recordStates<T>(StateSource<T> source) {
  final List<T> states = <T>[];
  final StateSubscription subscription = source.subscribe(states.add);
  addTearDown(subscription.cancel);
  return states;
}
