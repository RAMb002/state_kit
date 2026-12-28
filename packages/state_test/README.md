<p align="center">
  <img src="../../assets/banners/state_test.png"
   width="100%"
   alt="state_test"
   style="border-radius: 16px;"
   />
</p>

<p align="center">
  <a href="https://github.com/RAMb002/state_kit/actions/workflows/build.yml"><img src="https://github.com/RAMb002/state_kit/actions/workflows/build.yml/badge.svg" alt="Build"></a>
  <a href="https://app.codecov.io/gh/RAMb002/state_kit?flags%5B0%5D=state_test"><img src="https://codecov.io/gh/RAMb002/state_kit/branch/main/graph/badge.svg?flag=state_test" alt="codecov"></a>
  <a href="https://opensource.org/license/bsd-2-clause/"><img src="https://img.shields.io/badge/License-BSD%202--Clause-blue.svg" alt="License: BSD 2-Clause"></a>
</p>

**state_test** is a testing package for [provider_kit](https://pub.dev/packages/provider_kit), [change_notifier_kit](https://pub.dev/packages/change_notifier_kit), [cubit_kit](https://pub.dev/packages/cubit_kit), and [mutations](https://pub.dev/packages/mutations). It tests which states a notifier, a Cubit, or a mutation goes through, in a few lines and without starting the app.

- **Short Tests** — Create an object, use it, and list the expected states in one `testStates` call.
- **Readable Matchers** — Compare loading, data, and error states by their content, lists included.
- **State Recording** — Record the states of any notifier or mutation in a normal test with `recordStates`.
- **Automatic Disposal** — Every object is disposed or closed when its test ends.
- **One Way for Every Kit** — Notifiers, state fields, Cubits, Blocs, and mutations are all tested with the same functions.

## Contents

- [Getting started](#getting-started)
- [Testing states](#testing-states)
  - [Preparing the object](#preparing-the-object)
  - [Testing a mutation inside a notifier](#testing-a-mutation-inside-a-notifier)
  - [Testing failures](#testing-failures)
  - [Waiting for delayed work](#waiting-for-delayed-work)
- [Recording states](#recording-states)
- [Matchers](#matchers)

---

## Getting started

Add it to the `dev_dependencies` of your `pubspec.yaml`, next to `flutter_test` or `test`:

```yaml
dev_dependencies:
  state_test: ^0.1.0
```

```dart
import 'package:state_test/state_test.dart';
```

A runnable example is in the [example](example/) folder.

## Testing states

`testStates` declares a test that checks which states an object goes through. Most tests need only three steps: create the object, use it, and list the states that must follow, in order:

```dart
testStates(
  'adds products',
  build: () => CounterNotifier(),
  act: (counter) {
    counter.increment();
    counter.increment();
  },
  expect: () => [1, 2],
);
```

The state before `act` is not part of the list. Leave `act` out when the object works on its own, such as a `FutureNotifier` or a `FutureCubit` that loads its data when it is created:

```dart
testStates(
  'loads the products',
  build: () => ProductsNotifier(FakeRepository()),
  expect: () => [
    isAsyncData(['Lamp', 'Chair']),
  ],
);
```

**Steps:** `build` · `setUp` · `source` · `act` · `throws` · `wait` · `expect` · `verify`

- `build` — creates the object.
- `setUp` — prepares the object. Its states are not part of the test.
- `source` — selects something inside the object to follow, instead of the object itself.
- `act` — uses the object.
- `throws` — the error that `act` is meant to fail with.
- `wait` — gives delayed work time to finish.
- `expect` — returns the expected states, as values or [matchers](#matchers).
- `verify` — checks anything else at the end, such as the calls of a repository.

### Preparing the object

Use `setUp` for everything that must happen before the part you want to test, such as waiting for the first load:

```dart
testStates(
  'rebuild shows loading, then the products',
  build: () => ProductsNotifier(FakeRepository()),
  setUp: (notifier) => notifier.ensureLoaded(),
  act: (notifier) => notifier.rebuild(),
  expect: () => [
    isAsyncLoading(),
    isAsyncData(['Lamp', 'Chair']),
  ],
);
```

### Testing a mutation inside a notifier

`testStates` follows the state of the notifier itself. Use `source` to follow a mutation or a `StateField` inside it instead, in the same way as in the state widgets:

```dart
testStates(
  'shows an error when saving fails',
  build: () => ProductsNotifier(OfflineRepository()),
  source: (notifier) => notifier.saveMutation,
  act: (notifier) => notifier.save('Table'),
  expect: () => [
    isMutationLoading(),
    isMutationError(isA<OfflineException>()),
  ],
);
```

`source` also makes it possible to test classes that have no state themselves, such as a form or a controller that contains mutations.

### Testing failures

A failed load and a failed mutation are states, so list them in `expect`:

```dart
testStates(
  'shows an error when the device is offline',
  build: () => ProductsNotifier(OfflineRepository()),
  expect: () => [isAsyncError(isA<OfflineException>())],
);
```

A method such as `refresh` also fails with the error for the code that awaits it. Pass the error as `throws` to expect both:

```dart
testStates(
  'refresh fails when the device is offline',
  build: () => ProductsNotifier(OfflineRepository()),
  act: (notifier) => notifier.refresh(),
  throws: isA<OfflineException>(),
  expect: () => [isAsyncError(isA<OfflineException>())],
);
```

### Waiting for delayed work

`testStates` waits for the future that `act` returns. Use `wait` for work that starts later, such as a debounced search:

```dart
testStates(
  'searches once when the user stops typing',
  build: () => ProductsNotifier(FakeRepository()),
  setUp: (notifier) => notifier.ensureLoaded(),
  act: (notifier) {
    notifier.search('L');
    notifier.search('Lamp');
  },
  wait: const Duration(milliseconds: 400),
  expect: () => [
    isAsyncLoading(),
    isAsyncData(['Lamp']),
  ],
);
```

## Recording states

`recordStates` returns a list that receives every new state until the test ends. Use it in a normal test when `testStates` does not fit, for example to follow a notifier and its mutation at the same time:

```dart
test('saving a product adds it to the list', () async {
  final ProductsNotifier notifier = ProductsNotifier(FakeRepository());
  addTearDown(notifier.dispose);
  await notifier.ensureLoaded();

  final List<AsyncState<List<String>>> products = recordStates(notifier);
  final List<MutationState<void>> saving = recordStates(notifier.saveMutation);

  await notifier.save('Table');

  expect(saving, [isMutationLoading(), isMutationSuccess()]);
  expect(products, [
    isAsyncData(['Lamp', 'Chair', 'Table']),
  ]);
});
```

`recordStates` does not dispose the notifier, because the test created it. A Cubit delivers its states a moment later, so add `await pumpEventQueue();` before `expect`.

## Matchers

A plain comparison of two states fails when their data is a list, because Dart compares lists by identity. The matchers compare the content, and they show what is different when a test fails:

| `AsyncState` | `MutationState` |
| --- | --- |
| `isAsyncInitial()` | `isMutationIdle()` |
| `isAsyncLoading()` | `isMutationLoading()` |
| `isAsyncData(data)` | `isMutationSuccess(data)` |
| `isAsyncError(error)` | `isMutationError(error)` |

The data and the error can be a value or another matcher, and both are optional:

```dart
isAsyncData(['Lamp', 'Chair'])
isAsyncData(hasLength(2))
isAsyncData()
```

Use `having` to check anything else, such as the message of an error:

```dart
isAsyncError().having((state) => state.message, 'message', 'No connection')
```

The matchers work wherever a matcher is accepted: in `testStates`, in `expect`, and in the `expect` of a `blocTest`.

---

<!-- #include root:contribute -->

### Contribute and connect

- **Bugs and features:** Open an issue in the [issue tracker](https://github.com/RAMb002/state_kit/issues).
- **Contributing:** Pull requests are welcome. Please read the [contributing guide](https://github.com/RAMb002/state_kit/blob/main/CONTRIBUTING.md) first.
- **Connect with me:** [ramprasanth.dev](https://ramprasanth.dev)

<!-- #endinclude -->
