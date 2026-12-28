/// Calls `dispose` or `close` of [object], and waits for it.
///
/// Notifiers, mutations, and Cubits share no type with such a method. An
/// object without one needs no cleanup.
Future<void> disposeObject(Object object) async {
  final dynamic target = object;
  final Object? cleanUp =
      _find(() => target.dispose) ?? _find(() => target.close);
  if (cleanUp is! Object? Function()) return;

  final Object? result = cleanUp();
  if (result is Future<Object?>) await result;
}

/// The method that [read] returns, or null when the object does not have it.
Object? _find(Object? Function() read) {
  try {
    return read();
  } on NoSuchMethodError {
    return null;
  }
}
