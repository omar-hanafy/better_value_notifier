import 'dart:async';

import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/equal_value_notifier.dart';

void main() {
  group('reactive extensions contract', () {
    test(
      'map, select, distinct, and combine only notify on meaningful change',
      () {
        final source = ValueNotifier<int>(1);
        final mapped = source.map((value) => value.isEven);
        final selected = source.select((value) => value % 2);
        final distinct = source.distinct();
        final second = ValueNotifier<int>(10);
        final combined = source.combine(
          second,
          (first, other) => first + other,
        );

        var mappedCount = 0;
        var selectedCount = 0;
        var distinctCount = 0;
        var combinedCount = 0;

        mapped.addListener(() => mappedCount++);
        selected.addListener(() => selectedCount++);
        distinct.addListener(() => distinctCount++);
        combined.addListener(() => combinedCount++);

        source.value = 3;
        expect(mappedCount, 0);
        expect(selectedCount, 0);
        expect(distinctCount, 1);
        expect(combinedCount, 1);

        source.value = 4;
        expect(mapped.value, isTrue);
        expect(selected.value, 0);
        expect(mappedCount, 1);
        expect(selectedCount, 1);
        expect(distinctCount, 2);
        expect(combinedCount, 2);

        second.value = 20;
        expect(combined.value, 24);
        expect(combinedCount, 3);

        mapped.dispose();
        selected.dispose();
        distinct.dispose();
        combined.dispose();
        source.dispose();
        second.dispose();
      },
    );

    test('derived values subscribe once per source instance', () {
      final first = EqualValueNotifier(1);
      final second = EqualValueNotifier(2);
      final derived = DerivedValueListenable<int>.compute(
        dependencies: [first, first, second],
        compute: () => first.value + second.value,
      );
      expect(first.listenerCount, 1);
      expect(second.listenerCount, 1);
      second.value = 3;
      expect(derived.value, 4);

      derived.dispose();
      expect(first.listenerCount, 0);
      expect(second.listenerCount, 0);
      first.dispose();
      second.dispose();
    });

    test('onChange remover stops callbacks', () {
      final notifier = ValueNotifier<int>(0);
      final values = <int>[];

      final remove = notifier.onChange(values.add);
      notifier.value = 1;
      notifier.value = 2;
      remove();
      notifier.value = 3;

      expect(values, [1, 2]);
      notifier.dispose();
    });

    test('debounce emits only the settled value', () async {
      final notifier = ValueNotifier<int>(0);
      final completer = Completer<int>();

      final remove = notifier.debounce(const Duration(milliseconds: 10), (
        value,
      ) {
        if (!completer.isCompleted) {
          completer.complete(value);
        }
      });

      notifier.value = 1;
      notifier.value = 2;
      notifier.value = 3;

      expect(await completer.future, 3);

      remove();
      notifier.dispose();
    });

    test(
      'stream calls direct listeners before listen and writes return',
      () async {
        final notifier = EqualValueNotifier(1);
        final stream = notifier.stream;
        final firstValues = <int>[];
        final laterValues = <int>[];

        final first = stream.listen(firstValues.add);
        expect(firstValues, [1]);
        final later = stream.listen(laterValues.add);
        expect(laterValues, isEmpty);
        expect(notifier.listenerCount, 1);

        notifier.value = 2;
        expect(firstValues, [1, 2]);
        expect(laterValues, [2]);
        await first.cancel();
        expect(notifier.listenerCount, 1);
        notifier.value = 3;
        expect(firstValues, [1, 2]);
        expect(laterValues, [2, 3]);
        await later.cancel();
        expect(notifier.listenerCount, 0);

        final next = stream.listen(firstValues.add);
        expect(firstValues, [1, 2, 3]);
        await next.cancel();
        expect(notifier.listenerCount, 0);
        notifier.dispose();
      },
    );

    test(
      'asyncStream events carry references and onChange can record copies',
      () async {
        final items = ListNotifier<int>([]);
        final initial = items.value;
        final first = items.asyncStream.first;
        final history = <List<int>>[List.of(initial)];
        final stop = items.onChange((value) => history.add(List.of(value)));

        items.add(1);
        items.add(2);
        stop();

        expect(await first, same(initial));
        expect(initial, [1]);
        expect(history, [
          <int>[],
          [1],
          [1, 2],
        ]);
        items.dispose();
      },
    );

    test('asyncStream.first captures the value at subscription', () async {
      final notifier = EqualValueNotifier(1);
      final first = notifier.asyncStream.first;
      notifier.value = 2;

      expect(await first, 1);
      expect(notifier.listenerCount, 0);
      notifier.dispose();
    });

    test('asyncStream preserves updates made by its own listener', () async {
      final notifier = ValueNotifier<int>(0);
      final values = <int>[];
      final subscription = notifier.asyncStream.listen((value) {
        values.add(value);
        if (value == 1) notifier.value = 2;
      });
      notifier.value = 1;
      await Future<void>.delayed(Duration.zero);

      expect(values, [0, 1, 2]);
      await subscription.cancel();
      notifier.dispose();
    });

    test(
      'asyncStream subscriptions share and release the source listener',
      () async {
        final notifier = EqualValueNotifier(0);
        final stream = notifier.asyncStream;
        final firstValues = <int>[];
        final laterValues = <int>[];
        expect(notifier.listenerCount, 0);
        final first = stream.listen(firstValues.add);
        final later = stream.listen(laterValues.add);
        expect(notifier.listenerCount, 1);
        expect(firstValues, isEmpty);

        notifier.value = 1;
        await Future<void>.delayed(Duration.zero);
        expect(firstValues, [0, 1]);
        expect(laterValues, [1]);
        await first.cancel();
        expect(notifier.listenerCount, 1);
        notifier.value = 2;
        await Future<void>.delayed(Duration.zero);
        expect(firstValues, [0, 1]);
        expect(laterValues, [1, 2]);
        await later.cancel();
        expect(notifier.listenerCount, 0);

        notifier.value = 3;
        final next = stream.first;
        notifier.value = 4;
        expect(await next, 3);
        expect(notifier.listenerCount, 0);
        notifier.dispose();
      },
    );

    test('toValueNotifier mirrors stream events and reports onDone', () async {
      final controller = StreamController<int>();
      int? doneValue;
      final notifier = controller.stream.toValueNotifier(
        0,
        onDone: (value) => doneValue = value,
      );

      controller.add(1);
      await Future<void>.delayed(Duration.zero);
      controller.add(2);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.value, 2);

      await controller.close();
      await Future<void>.delayed(Duration.zero);

      expect(doneValue, 2);
      notifier.dispose();
    });

    test('disposing StreamValueNotifier prevents later updates', () async {
      final controller = StreamController<int>();
      final notifier = controller.stream.toValueNotifier(0);

      await controller.addStream(Stream<int>.fromIterable([1, 2]));
      await Future<void>.delayed(Duration.zero);
      expect(notifier.value, 2);

      notifier.dispose();

      controller.add(3);
      await Future<void>.delayed(Duration.zero);

      expect(notifier.value, 2);
      await controller.close();
    });
  });
}
