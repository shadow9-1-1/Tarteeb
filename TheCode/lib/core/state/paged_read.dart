import 'dart:async';

class ReadPage<T, C> {
  const ReadPage(this.items, this.next);
  final List<T> items;
  final C? next;
}

/// Complete results in bounded requests. A page failure never yields partial
/// totals. One deadline covers all pages; expiry prevents further requests.
Future<List<T>> readAllPages<T, C>({
  required Future<ReadPage<T, C>> Function(C? cursor, int limit) fetch,
  required void Function() checkSession,
  int pageSize = 100,
  Duration timeout = const Duration(seconds: 20),
}) async {
  if (pageSize <= 0) throw ArgumentError.value(pageSize, 'pageSize');
  final watch = Stopwatch()..start();
  final result = <T>[];
  C? cursor;
  do {
    checkSession();
    final remaining = timeout - watch.elapsed;
    if (remaining <= Duration.zero) {
      throw TimeoutException('Paged read expired');
    }
    final page = await fetch(cursor, pageSize).timeout(remaining);
    checkSession();
    if (page.items.length > pageSize ||
        (page.next != null && page.next == cursor)) {
      throw const FormatException('Invalid page boundary');
    }
    result.addAll(page.items);
    cursor = page.next;
    if (cursor != null) await Future<void>.delayed(Duration.zero);
  } while (cursor != null);
  return List.unmodifiable(result);
}
