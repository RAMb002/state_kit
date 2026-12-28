// Tests of a sign-in page. Run them with:
//
//   dart test example/state_test_example.dart

import 'package:async_state/async_state.dart';
import 'package:mutations/mutations.dart';
import 'package:state_test/state_test.dart';
import 'package:test/test.dart';

/// The code of the app.
class SignInController {
  SignInController(this.api);

  final AuthApi api;

  final Mutation<String> signInMutation = Mutation<String>();

  Future<void> signIn(String email) async {
    await signInMutation.run(() => api.signIn(email));
  }

  void dispose() => signInMutation.dispose();
}

abstract interface class AuthApi {
  /// Returns the name of the user.
  Future<String> signIn(String email);
}

class OfflineException implements Exception {
  const OfflineException();
}

/// A replacement for the real server.
class FakeAuthApi implements AuthApi {
  FakeAuthApi({this.isOffline = false});

  final bool isOffline;

  final List<String> emails = <String>[];

  @override
  Future<String> signIn(String email) async {
    if (isOffline) throw const OfflineException();
    emails.add(email);
    return 'Ada';
  }
}

void main() {
  // A mutation on its own.
  testStates(
    'a mutation shows loading, then its result',
    build: Mutation<String>.new,
    act: (mutation) => mutation.run(() async => 'Ada'),
    expect: () => [isMutationLoading(), isMutationSuccess('Ada')],
  );

  // The controller has no state, so `source` selects the mutation inside it.
  testStates(
    'signs in',
    build: () => SignInController(FakeAuthApi()),
    source: (controller) => controller.signInMutation,
    act: (controller) => controller.signIn('ada@example.com'),
    expect: () => [isMutationLoading(), isMutationSuccess('Ada')],
  );

  testStates(
    'shows an error when the device is offline',
    build: () => SignInController(FakeAuthApi(isOffline: true)),
    source: (controller) => controller.signInMutation,
    act: (controller) => controller.signIn('ada@example.com'),
    expect: () => [
      isMutationLoading(),
      isMutationError(isA<OfflineException>()),
    ],
  );

  // `recordStates` leaves the steps of the test to you.
  test('signs in as another user', () async {
    final FakeAuthApi api = FakeAuthApi();
    final SignInController controller = SignInController(api);
    addTearDown(controller.dispose);
    final List<MutationState<String>> states = recordStates(
      controller.signInMutation,
    );

    await controller.signIn('ada@example.com');
    states.clear();
    await controller.signIn('grace@example.com');

    expect(states, [isMutationLoading(), isMutationSuccess('Ada')]);
    expect(api.emails, ['ada@example.com', 'grace@example.com']);
  });

  // The matchers also work without the other functions.
  test('compares lists by their content', () {
    final AsyncState<List<String>> state = AsyncData<List<String>>([
      'Lamp',
      'Chair',
    ]);

    expect(state, isAsyncData(['Lamp', 'Chair']));
    expect(state, isAsyncData(hasLength(2)));
  });
}
