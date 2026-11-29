import 'package:flutter/foundation.dart';

/// Independent notification sources that compare equal to one another.
final class EqualValueNotifier extends ValueNotifier<int> {
  EqualValueNotifier(super.value);

  int listenerCount = 0;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    listenerCount++;
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    listenerCount--;
  }

  @override
  bool operator ==(Object other) => other is EqualValueNotifier;

  @override
  int get hashCode => runtimeType.hashCode;
}
