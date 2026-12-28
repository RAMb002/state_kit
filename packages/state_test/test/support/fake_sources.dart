import 'dart:async';

import 'package:state_core/state_core.dart';

/// A source that notifies at once, like a notifier.
class Counter implements StateSource<int>, Disposable {
  Counter([this._state = 0]);

  final List<StateSourceListener<int>> _listeners =
      <StateSourceListener<int>>[];

  int _state;

  int disposeCount = 0;

  int get listenerCount => _listeners.length;

  @override
  int get state => _state;

  set state(int value) {
    _state = value;
    for (final StateSourceListener<int> listener in _listeners.toList()) {
      listener(value);
    }
  }

  void increment() => state++;

  @override
  StateSubscription subscribe(StateSourceListener<int> listener) {
    void call(int state) => listener(state);
    _listeners.add(call);
    return StateSubscription(() => _listeners.remove(call));
  }

  @override
  void dispose() => disposeCount++;
}

/// A source that notifies later, and is closed instead of disposed, like a
/// Cubit.
class StreamCounter implements StateSource<int> {
  final StreamController<int> _controller = StreamController<int>.broadcast();

  int _state = 0;

  bool isClosed = false;

  @override
  int get state => _state;

  void increment() => _controller.add(++_state);

  @override
  StateSubscription subscribe(StateSourceListener<int> listener) {
    final StreamSubscription<int> subscription = _controller.stream.listen(
      listener,
    );
    return StateSubscription(() => unawaited(subscription.cancel()));
  }

  Future<void> close() async {
    await _controller.close();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    isClosed = true;
  }
}

/// An object without a state, with sources inside it.
class CounterForm {
  final Counter first = Counter();

  final Counter second = Counter();

  bool isDisposed = false;

  void dispose() => isDisposed = true;
}
