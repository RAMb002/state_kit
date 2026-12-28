import 'package:state_test/state_test.dart';
import 'package:test/test.dart';

import 'support/fake_sources.dart';

void main() {
  test('records every new state in order', () {
    final Counter counter = Counter(5);

    final List<int> states = recordStates(counter);
    expect(states, isEmpty);

    counter.increment();
    counter.state = 1;

    expect(states, <int>[6, 1]);
  });

  test('records a state that is equal to the previous one', () {
    final Counter counter = Counter();
    final List<int> states = recordStates(counter);

    counter.state = 0;
    counter.state = 0;

    expect(states, <int>[0, 0]);
  });

  test('records several sources separately', () {
    final Counter first = Counter();
    final Counter second = Counter();
    final List<int> firstStates = recordStates(first);
    final List<int> secondStates = recordStates(second);

    first.state = 1;
    second.state = 2;

    expect(firstStates, <int>[1]);
    expect(secondStates, <int>[2]);
  });

  test('goes on after the list is cleared', () {
    final Counter counter = Counter();
    final List<int> states = recordStates(counter);

    counter.state = 1;
    states.clear();
    counter.state = 2;

    expect(states, <int>[2]);
  });

  group('when the test ends', () {
    final Counter counter = Counter();
    late final List<int> states;

    test('it is recorded', () {
      states = recordStates(counter);
      counter.state = 1;

      expect(counter.listenerCount, 1);
    });

    test('it is no longer recorded', () {
      expect(counter.listenerCount, 0);

      counter.state = 2;
      expect(states, <int>[1]);
    });
  });
}
