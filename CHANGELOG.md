## 1.1.0

### Added

- `ValueListenable.asyncStream` delivers the current value asynchronously to the first subscriber after an idle period. Active subscribers receive later notifications in order. It supports `await notifier.asyncStream.first` and callbacks that update the same notifier. The existing `stream` getter keeps synchronous delivery.

### Fixed

- Derived listenables and `ListenablesBuilder` observe distinct source instances even when they compare equal. Throttled builders discard queued rebuilds that a parent rebuild has superseded.
- Fixed-length list and unmodifiable list/set factories keep their restrictions across refreshes until the backing collection is replaced. `SetNotifier.castFrom` keeps tracking its source across refreshes.
- Read-only views returned by the notifier, including `where`, `reversed`, and map keys, follow repeated mutations and refreshes. Replacing the backing collection leaves existing views attached to the outgoing collection.
- `SetNotifier.refresh()` notifies listeners when the backing set compares equal to a fresh copy.
- `ListNotifier.join` honors its separator, and `toList(growable: false)` returns a fixed-length copy.

## 1.0.0

### Added

- Initial stable package release for `better_value_notifier`.
- Typed notifier wrappers for primitive values, collections, and common Flutter types.
- Contract-driven tests covering deep mutation, eager callback mutation boundaries, reactive extensions, and widget rebuild behavior.

### Changed

- Collection notifiers own their internal collection state instead of aliasing the source collection.
- `ListNotifier`, `MapNotifier`, and `SetNotifier` expose `mutate(...)` as an explicit notification boundary for nested and in-place mutation.
- Eager callback-based collection methods refresh after execution so inner mutations done inside those callbacks are observable.
