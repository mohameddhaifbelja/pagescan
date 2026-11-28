/// Runs async jobs one at a time in the order they were queued.
final class SerialQueue {
  Future<void> _tail = Future.value();

  /// Runs [job] once every job queued before it has finished; its failure reaches only its caller.
  Future<T> run<T>(Future<T> Function() job) {
    final result = _tail.then((_) => job());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
