/// Evaluates [fn] and returns `null` if it throws a domain or runtime error
/// ([UnsupportedError], [ArgumentError], [StateError], or [Exception]).
T? safeEval<T>(T Function() fn) {
  try {
    return fn();
  } on UnsupportedError {
    return null;
  } on ArgumentError {
    return null;
  } on StateError {
    return null;
  } on Exception {
    return null;
  }
}
