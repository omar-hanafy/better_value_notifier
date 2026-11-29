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

  /// Selects an iterable from the backing collection visible to the caller.
  Iterable<E> select<E>(C collection, Iterable<E> Function(C) select) {
    // A subclass may override its getter to expose a different collection.
    final source = identical(collection, value) ? _source : _Source(collection);
    return _ViewIterable(() => select(source.value));
  }

  /// Commits [next] and returns whether the notifier should deliver a change.
  bool assign(C next) {
    final source = _source;
    if (identical(next, source.refreshTarget)) {
      source.refreshTarget = null;
      source.value = next;
      return true;
    }
    if (source.value == next) return false;
    // Replacements may themselves be views of the outgoing collection.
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
