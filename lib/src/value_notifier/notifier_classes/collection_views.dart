/// Owns a notifier's current collection and its retained read-only views.
///
/// Collection notifiers override both `ValueNotifier.value` accessors and give the
/// superclass a constant empty collection so it never retains an obsolete value.
final class CollectionValue<C extends Object> {
  /// Starts a group of views for [initial] with optional factory-specific copying.
  CollectionValue(C initial, {C Function(C)? copyForRefresh})
    : _source = _Source(initial, copyForRefresh);

  _Source<C> _source;

  /// The collection currently exposed by the notifier.
  C get value => _source.value;

  /// Selects an iterable from the collection exposed by [readValue].
  Iterable<E> select<E>(
    C Function() readValue,
    Iterable<E> Function(C) select,
  ) {
    final exposed = readValue();
    final source = _source;
    if (!identical(exposed, source.value)) source.readProjection ??= readValue;
    return source.select(select);
  }

  /// Commits [next] and returns whether the notifier should deliver a change.
  bool assign(C next) {
    final source = _source;
    // A subclass setter can normalize the proposed snapshot before forwarding
    // it. Consume the refresh before its notification can reenter the setter.
    final proposed = source.refreshTarget;
    if (proposed != null) {
      // Forwarding the existing backing can decline the proposed snapshot.
      // Keep the request pending if the setter later forwards another value.
      if (identical(next, source.value) && !identical(next, proposed)) {
        return false;
      }
      source.refreshTarget = null;
      source.value = next;
      return true;
    }
    if (source.value == next) return false;
    // Replacements may themselves be views of the outgoing collection.
    _source.detach();
    _source = _Source(next);
    return true;
  }

  /// Publishes a fresh snapshot through the notifier's overridable setter.
  void refresh(C current, C Function(C) copy, void Function(C) publish) {
    final source = _source;
    final next = (source.copyForRefresh ?? copy)(current);
    final previousTarget = source.refreshTarget;
    source.refreshTarget = next;
    try {
      publish(next);
    } finally {
      source.refreshTarget = previousTarget;
    }
  }
}

final class _Source<C extends Object> {
  _Source(this.value, [this.copyForRefresh]);

  C value;
  final C Function(C)? copyForRefresh;
  C? refreshTarget;
  C Function()? readProjection;

  Iterable<E> select<E>(Iterable<E> Function(C) select) =>
      _ViewIterable(() => select(readProjection?.call() ?? value));

  void detach() {
    final read = readProjection;
    if (read == null) return;
    // Capture the final outgoing projection even when its views have not been
    // iterated since the last write. Only active views can call back to the owner.
    value = read();
    readProjection = null;
  }
}

final class _ViewIterable<E> extends Iterable<E> {
  _ViewIterable(this._read);

  final Iterable<E> Function() _read;

  @override
  Iterator<E> get iterator => _read().iterator;

  @override
  int get length => _read().length;

  @override
  E elementAt(int index) => _read().elementAt(index);

  @override
  bool contains(Object? element) => _read().contains(element);
}
