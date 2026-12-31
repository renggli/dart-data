/// Returns the [Type] literal for type argument [T], including nullable types
/// such as `typeOf<Object?>()`.
Type typeOf<T>() => T;

/// Returns `true` if [T] is an unconstrained top type (`Object`, `Object?`, or
/// `dynamic`).
bool isGeneralType<T>() =>
    T == Object || T == dynamic || typeOf<T>() == typeOf<Object?>();
