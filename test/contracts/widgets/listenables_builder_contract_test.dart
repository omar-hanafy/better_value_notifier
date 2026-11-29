import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/equal_value_notifier.dart';

enum _BuilderChange { source, threshold, predicate }

void main() {
  group('ListenablesBuilder contract', () {
    testWidgets('rebuilds when any source changes', (tester) async {
      final first = ValueNotifier<int>(0);
      final second = ValueNotifier<int>(0);
      var buildCount = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListenablesBuilder(
            listenables: [first, second],
            builder: (context) {
              buildCount++;
              return Text('${first.value}:${second.value}');
            },
          ),
        ),
      );

      expect(find.text('0:0'), findsOneWidget);
      expect(buildCount, 1);

      first.value = 1;
      await tester.pump();
      expect(find.text('1:0'), findsOneWidget);

      second.value = 2;
      await tester.pump();
      expect(find.text('1:2'), findsOneWidget);
      expect(buildCount, 3);

      first.dispose();
      second.dispose();
    });

    testWidgets('buildWhen suppresses rebuilds when false', (tester) async {
      final notifier = ValueNotifier<int>(0);
      var buildCount = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListenablesBuilder(
            listenables: [notifier],
            buildWhen: () => false,
            builder: (context) {
              buildCount++;
              return Text('${notifier.value}');
            },
          ),
        ),
      );

      notifier.value = 1;
      await tester.pump();

      expect(buildCount, 1);
      expect(find.text('0'), findsOneWidget);

      notifier.dispose();
    });

    testWidgets('listens once to each distinct source instance', (
      tester,
    ) async {
      final first = EqualValueNotifier(1);
      final second = EqualValueNotifier(2);
      await tester.pumpWidget(
        ListenablesBuilder(
          listenables: [first, null, first, second],
          builder: (_) => Text(
            '${first.value}:${second.value}',
            textDirection: TextDirection.ltr,
          ),
        ),
      );
      expect(first.listenerCount, 1);
      expect(second.listenerCount, 1);
      second.value = 3;
      await tester.pump();
      expect(find.text('1:3'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(first.listenerCount, 0);
      expect(second.listenerCount, 0);
      first.dispose();
      second.dispose();
    });

    testWidgets('threshold delays but does not drop the latest update', (
      tester,
    ) async {
      final notifier = ValueNotifier<int>(0);
      var buildCount = 0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListenablesBuilder(
            listenables: [notifier],
            threshold: const Duration(milliseconds: 100),
            builder: (context) {
              buildCount++;
              return Text('${notifier.value}');
            },
          ),
        ),
      );

      notifier.value = 1;
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      expect(buildCount, 2);

      notifier.value = 2;
      await tester.pump();
      expect(buildCount, 2);

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('2'), findsOneWidget);
      expect(buildCount, 3);

      notifier.dispose();
    });

    testWidgets('an idle threshold expires before the next notification', (
      tester,
    ) async {
      final source = ValueNotifier<int>(0);
      await tester.pumpWidget(
        ListenablesBuilder(
          listenables: [source],
          threshold: const Duration(milliseconds: 100),
          builder: (_) =>
              Text('${source.value}', textDirection: TextDirection.ltr),
        ),
      );
      source.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      source.value = 2;
      await tester.pump();
      expect(find.text('2'), findsOneWidget);
      source.dispose();
    });

    testWidgets('sustained changes rebuild at most once per threshold', (
      tester,
    ) async {
      final source = ValueNotifier<int>(0);
      final builds = <int>[];
      await tester.pumpWidget(
        ListenablesBuilder(
          listenables: [source],
          threshold: const Duration(milliseconds: 100),
          builder: (_) {
            builds.add(source.value);
            return const SizedBox();
          },
        ),
      );
      source.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      source.value = 2;
      source.value = 3;
      await tester.pump(const Duration(milliseconds: 39));
      expect(builds, [0, 1]);
      await tester.pump(const Duration(milliseconds: 1));
      expect(builds, [0, 1, 3]);

      source.value = 4;
      await tester.pump(const Duration(milliseconds: 70));
      source.value = 5;
      await tester.pump();
      expect(builds, [0, 1, 3]);
      await tester.pump(const Duration(milliseconds: 30));
      expect(builds, [0, 1, 3, 5]);
      source.dispose();
    });

    for (final change in _BuilderChange.values) {
      testWidgets('a changed ${change.name} invalidates pending updates', (
        tester,
      ) async {
        final first = ValueNotifier<int>(0);
        final second = ValueNotifier<int>(0);
        var source = first;
        var threshold = const Duration(milliseconds: 100);
        var predicate = () => true;
        var builds = 0;
        Future<void> show() => tester.pumpWidget(
          ListenablesBuilder(
            listenables: [source],
            threshold: threshold,
            buildWhen: predicate,
            builder: (_) {
              builds++;
              return const SizedBox();
            },
          ),
        );
        await show();
        source.value = 1;
        await tester.pump();
        source.value = 2;
        await tester.pump();
        switch (change) {
          case _BuilderChange.source:
            source = second;
          case _BuilderChange.threshold:
            threshold = const Duration(milliseconds: 200);
          case _BuilderChange.predicate:
            predicate = () => false;
        }
        await show();
        final afterUpdate = builds;
        await tester.pump(const Duration(milliseconds: 100));
        expect(builds, afterUpdate);
        first.dispose();
        second.dispose();
      });
    }

    testWidgets('a parent rebuild preserves the active throttle window', (
      tester,
    ) async {
      final source = EqualValueNotifier(0);
      Future<void> show() => tester.pumpWidget(
        ListenablesBuilder(
          listenables: [source],
          threshold: const Duration(milliseconds: 100),
          buildWhen: () => source.value >= 0,
          builder: (_) =>
              Text('${source.value}', textDirection: TextDirection.ltr),
        ),
      );
      await show();
      source.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await show();
      source.value = 2;
      await tester.pump();
      expect(find.text('1'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('2'), findsOneWidget);

      source.value = 3;
      await tester.pumpWidget(const SizedBox.shrink());
      expect(source.listenerCount, 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      source.dispose();
    });

    testWidgets('resubscribes when listenables change', (tester) async {
      final first = ValueNotifier<int>(0);
      final second = ValueNotifier<int>(10);
      var useSecond = false;

      Future<void> pumpHarness() {
        return tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ListenablesBuilder(
              listenables: [useSecond ? second : first],
              builder: (context) {
                final active = useSecond ? second : first;
                return Text('${active.value}');
              },
            ),
          ),
        );
      }

      await pumpHarness();
      expect(find.text('0'), findsOneWidget);

      useSecond = true;
      await pumpHarness();
      expect(find.text('10'), findsOneWidget);

      second.value = 11;
      await tester.pump();
      expect(find.text('11'), findsOneWidget);

      first.value = 1;
      await tester.pump();
      expect(find.text('11'), findsOneWidget);

      first.dispose();
      second.dispose();
    });

    testWidgets('disposing the widget removes listeners safely', (
      tester,
    ) async {
      final notifier = ValueNotifier<int>(0);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListenablesBuilder(
            listenables: [notifier],
            builder: (context) => Text('${notifier.value}'),
          ),
        ),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      notifier.value = 1;
      await tester.pump();

      expect(find.text('1'), findsNothing);

      notifier.dispose();
    });
  });
}
