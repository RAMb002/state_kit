import 'package:rate_kit/rate_kit.dart';

Future<void> main() async {
  // Searches once, when the user stops typing.
  final Debounce search = Debounce();
  for (final String text in ['f', 'flu', 'flutter']) {
    search.run(() => print('Searching for "$text"'));
  }
  await Future<void>.delayed(const Duration(milliseconds: 400));
  search.dispose();

  // Runs the first tap, and ignores the others for a moment.
  final Throttle refresh = Throttle();
  for (final int tap in [1, 2, 3]) {
    refresh.run(() => print('Refreshing after tap $tap'));
  }
  refresh.dispose();

  // Saves every product on its own, because each has its own key.
  final Debounce save = Debounce();
  save.run(() => print('Saving 1 lamp'), key: 'lamp');
  save.run(() => print('Saving 2 lamps'), key: 'lamp');
  save.run(() => print('Saving 1 chair'), key: 'chair');
  await Future<void>.delayed(const Duration(milliseconds: 400));
  save.dispose();
}
