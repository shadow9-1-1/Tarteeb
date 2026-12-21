abstract interface class AccountDeletionRepository {
  /// The ready session supplies the owner. A successful return means the
  /// server acknowledged an immutable request, not that removal has finished.
  Future<void> enqueue({required String password});
}

class DeletionFailure implements Exception {
  const DeletionFailure(this.message);
  final String message;
}

class DeletionPending implements Exception {
  const DeletionPending();
  static const message =
      'This account is scheduled for deletion. Its workspace is locked.';
}
