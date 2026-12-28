import 'package:state_test/src/internal/dispose_object.dart';
import 'package:test/test.dart';

void main() {
  test('calls dispose', () async {
    final _Disposable object = _Disposable();

    await disposeObject(object);

    expect(object.calls, <String>['dispose']);
  });

  test('calls close when there is no dispose, and waits for it', () async {
    final _Closable object = _Closable();

    await disposeObject(object);

    expect(object.calls, <String>['close', 'closed']);
  });

  test('prefers dispose to close', () async {
    final _Both object = _Both();

    await disposeObject(object);

    expect(object.calls, <String>['dispose']);
  });

  test('waits for an asynchronous dispose', () async {
    final _AsyncDisposable object = _AsyncDisposable();

    await disposeObject(object);

    expect(object.isDisposed, isTrue);
  });

  test('accepts optional parameters', () async {
    final _WithOptions object = _WithOptions();

    await disposeObject(object);

    expect(object.isDisposed, isTrue);
  });

  test('does nothing for an object without a method to call', () async {
    await disposeObject(Object());
    await disposeObject(_OtherDispose());
    await disposeObject(_OtherClose());
  });

  test('does not hide an error of the disposal', () async {
    await expectLater(disposeObject(_Broken()), throwsNoSuchMethodError);
  });
}

class _Disposable {
  final List<String> calls = <String>[];

  void dispose() => calls.add('dispose');
}

class _Closable {
  final List<String> calls = <String>[];

  Future<void> close() async {
    calls.add('close');
    await Future<void>.delayed(Duration.zero);
    calls.add('closed');
  }
}

class _Both extends _Disposable {
  void close() => calls.add('close');
}

class _AsyncDisposable {
  bool isDisposed = false;

  Future<void> dispose() async {
    await Future<void>.delayed(Duration.zero);
    isDisposed = true;
  }
}

class _WithOptions {
  bool isDisposed = false;

  void dispose({bool force = false}) => isDisposed = true;
}

class _OtherDispose {
  final bool dispose = false;
}

/// Cannot be called without an argument.
class _OtherClose {
  void close(int code) {}
}

class _Broken {
  void dispose() {
    final dynamic object = Object();
    object.missingMethod();
  }

  void close() {}
}
