# better_value_notifier

Typed `ValueNotifier` wrappers, reactive extensions, and small builder widgets for Flutter.

`better_value_notifier` is designed for apps that want the simplicity of `ValueNotifier`, but with:

- typed notifier classes for common value kinds
- collection-aware mutation boundaries
- derived listenables and stream bridging
- lightweight widget helpers for rebuilding from listenables

## Features

- Primitive notifiers like `BoolNotifier`, `IntNotifier`, `DoubleNotifier`, `NumNotifier`, `StringNotifier`, `DateTimeNotifier`, `DurationNotifier`, `UriNotifier`, `ThemeModeNotifier`, and `BrightnessNotifier`
- Collection notifiers like `ListNotifier`, `MapNotifier`, and `SetNotifier`
- Reactive helpers like `map`, `select`, `distinct`, and `combine`
- Stream bridging through `StreamValueNotifier` and `toValueNotifier(...)`
- Widget helpers like `ListenablesBuilder` plus `builder(...)` extensions on `Listenable` and `ValueListenable`

## Install

```yaml
dependencies:
  better_value_notifier: ^1.1.0
```

## Quick start

```dart
import 'package:better_value_notifier/better_value_notifier.dart';

final enabled = false.notifier;
final counter = 0.notifier;
final tags = <String>['flutter', 'dart'].notifier;

final isEven = counter.map((value) => value.isEven);
```

## Basic usage

The following examples share these imports.

```dart
import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter/widgets.dart' show Text;
```

### Primitive values

```dart
final enabled = true.notifier;
enabled.toggle();
enabled.setFalse();

final themeMode = ThemeMode.system.notifier;
themeMode.setDark();
```

### Collection values

```dart
final items = <String>['a', 'b'].notifier;

items.add('c');

items.mutate((list) {
  list.add('d');
  list.remove('a');
});
```

### Derived values

```dart
final firstName = ValueNotifier('Omar');
final lastName = ValueNotifier('Hanafy');

final fullName = firstName.combine(
  lastName,
  (first, last) => '$first $last',
);
```

### Stream bridge

```dart
final notifier = stream.toValueNotifier(
  initialValue,
  onDone: (latestValue) {
    debugPrint('done with $latestValue');
  },
);
```

Use `notifier.stream.listen(callback)` for synchronous delivery. When the first
listener subscribes, its callback receives the current value during `listen`.
Pausing a subscription buffers its events.
Once resumed, it drains the backlog before returning to synchronous delivery.

For `first` or a callback that writes back to the same notifier, use
`notifier.asyncStream`. Its first subscriber after an idle period receives the
value captured at subscription. Subscribers who join while the stream is active receive future
updates in order. Both broadcast streams detach from the source when their
last listener cancels. Mutable
values are passed by reference. To record collection contents at the time of
each notification, copy them in a synchronous callback.

```dart
final counter = 0.notifier;
final first = counter.asyncStream.first;
counter.value = 1;
final initial = await first; // 0
```

### Widget helpers

```dart
ListenablesBuilder(
  listenables: [firstName, lastName],
  builder: (context) {
    return Text('${firstName.value} ${lastName.value}');
  },
);
```

## Notification model

The package follows a clear contract for when listeners are notified.

### 1. Explicit mutators notify

Collection writes like `add`, `remove`, `[]=`, `clear`, `updateAll`, `sort`, and `retainWhere` notify automatically.

### 2. `mutate(...)` is the explicit in-place mutation boundary

Use `mutate(...)` when you want to perform multiple collection changes or nested changes and notify exactly once at the end.

```dart
users.mutate((list) {
  list.add(user);
  list.sort((a, b) => a.name.compareTo(b.name));
});
```

### 3. Direct deep mutation through `.value` is not auto-detected

If you mutate an inner object directly, call `refresh()`, `update(...)`, `replace(...)`, or `mutate(...)` afterward.

```dart
users.value.first.name = 'Updated';
users.refresh();
```

### 4. Eager callback-based collection methods refresh after execution

Methods like `forEach`, `fold`, `reduce`, `every`, `any`, `firstWhere`, `lastWhere`, `singleWhere`, and list index-search helpers act as notification boundaries for collection notifiers.

### 5. Lazy adapters stay pure

Methods like `where`, `map`, `expand`, `takeWhile`, and `skipWhile` do not notify when created.

Read-only views returned by the package, such as `ListNotifier.where`,
`ListNotifier.reversed`, and `MapNotifier.keys`, observe writes and refreshes
of the collection that created them. Assigning a new collection to `.value`
leaves those views attached to the outgoing collection. Dart's `indexed` and
`nonNulls` extensions iterate the notifier itself and see the replacement.
Use `toList()` for a snapshot. A mutable view from `cast()` writes through to
the backing collection held when it was created.

### 6. Immutable-style wrappers keep read methods pure

Wrappers like `StringNotifier`, `UriNotifier`, `DateTimeNotifier`, `DurationNotifier`, and `ColorNotifier` do not notify for read or transform helpers that return new values.

## Public API

- `better_value_notifier.dart`
  Full package export
- `extensions.dart`
  Reactive and convenience extensions
- `notifier_classes.dart`
  Typed notifier classes
- `widgets.dart`
  Widget helpers

## Notes

- `ThemeModeNotifier` works with `ThemeMode` from the Flutter SDK’s `package:flutter/material.dart`.
- Collection notifiers own their internal collection state instead of aliasing the source collection passed into the constructor.
- `refresh()` always notifies, even if the outer value is unchanged.
- `update(...)` force-notifies when the incoming value is effectively unchanged.
- `StreamValueNotifier` should be disposed when no longer needed so the stream subscription is cancelled.
