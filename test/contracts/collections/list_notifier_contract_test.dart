import 'dart:collection';
import 'dart:math';

import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/mutable_models.dart';
import '../../helpers/notification_probe.dart';

void main() {
  group('ListNotifier contract', () {
    test('owns its initial collection state', () {
      final source = <int>[1, 2];
      final notifier = ListNotifier<int>(source);

      source.add(3);

      expect(notifier.value, [1, 2]);
    });

    group('fixed-length lists', () {
      final factories = <String, ListNotifier<int> Function()>{
        'filled': () => ListNotifier.filled(2, 1),
        'generate': () => ListNotifier.generate(2, (i) => i, growable: false),
        'empty': ListNotifier<int>.empty,
        'from': () => ListNotifier.from([1, 2], growable: false),
        'of': () => ListNotifier.of([1, 2], growable: false),
        'toList': () => ListNotifier([1, 2]).toList(growable: false),
      };
      for (final factory in factories.entries) {
        test('${factory.key} keeps its length across refreshes', () {
          final notifier = factory.value();
          final before = notifier.value;
          withProbe(notifier, (probe) {
            expect(() => notifier.add(3), throwsUnsupportedError);
            if (notifier.isNotEmpty) {
              notifier[0] = 9;
            } else {
              notifier.refresh();
            }
            expect(notifier.value, isNot(same(before)));
            if (before.isNotEmpty) {
              before[0] = 7;
              expect(notifier[0], 9);
            }
            expect(() => notifier.add(3), throwsUnsupportedError);
            notifier.update(notifier.value);
            expect(() => notifier.value.add(3), throwsUnsupportedError);
            expect(probe.count, 2);
          });
        });
      }
    });

    test(
      'unmodifiable lists stay read-only across notification boundaries',
      () {
        final notifier = ListNotifier.unmodifiable([1, 2]);
        final before = notifier.value;
        withProbe(notifier, (probe) {
          expect(notifier.any((v) => v == 1), isTrue);
          expect(notifier.value, isNot(same(before)));
          expect(() => notifier[0] = 9, throwsUnsupportedError);
          notifier.mutate((list) => list.length);
          expect(() => notifier.value.add(3), throwsUnsupportedError);
          expect(probe.count, 2);
        });
      },
    );

    test('list replacements acquire their own mutation behavior', () {
      final notifier = ListNotifier.unmodifiable([1]);
      final assigned = [2];
      notifier.value = assigned;
      expect(notifier.value, same(assigned));
      notifier.refresh();
      notifier.add(3);
      expect(notifier.value, [2, 3]);
      expect(assigned, [2]);

      final fixed = ListNotifier.filled(1, 0);
      final replacement = [4];
      fixed.update(replacement);
      fixed.refresh();
      fixed.add(5);
      expect(fixed.value, [4, 5]);
      expect(replacement, [4]);
    });

    test('direct deep mutation does not notify until refresh or update', () {
      final notifier = ListNotifier<MutableUser>([
        MutableUser('a'),
        MutableUser('b'),
      ]);

      withProbe(notifier, (probe) {
        notifier.value.first.name = 'changed';
        expectNoNotification(probe);

        notifier.refresh();
        expectSingleNotification(probe);
      });

      final backing = notifier.value;
      backing.first.name = 'updated';
      withProbe(notifier, (probe) {
        notifier.update(backing);
        expectSingleNotification(probe);
        expect(notifier.value.first.name, 'updated');
        expect(identical(notifier.value, backing), isFalse);
      });
    });

    test(
      'refresh creates a new list identity and update with a new list notifies once',
      () {
        final notifier = ListNotifier<int>([1, 2, 3]);
        final beforeRefresh = notifier.value;

        withProbe(notifier, (probe) {
          notifier.refresh();
          expectSingleNotification(probe);
          expect(identical(notifier.value, beforeRefresh), isFalse);
        });

        withProbe(notifier, (probe) {
          notifier.update([4, 5, 6]);
          expectSingleNotification(probe);
          expect(notifier.value, [4, 5, 6]);
        });
      },
    );

    test('mutate notifies exactly once and returns the action result', () {
      final notifier = ListNotifier<int>([1, 2, 3]);

      withProbe(notifier, (probe) {
        final removed = notifier.mutate((list) {
          list.add(4);
          list.removeAt(0);
          return list.removeLast();
        });

        expect(removed, 4);
        expect(notifier.value, [2, 3]);
        expectSingleNotification(probe);
        expect(probe.snapshots.single, [2, 3]);
      }, snapshot: () => List<int>.from(notifier.value));
    });

    test('mutate notifies even when nothing changes', () {
      final notifier = ListNotifier<int>([1, 2, 3]);

      withProbe(notifier, (probe) {
        notifier.mutate((list) => list.contains(1));
        expectSingleNotification(probe);
      });
    });

    group('explicit mutators notify exactly once', () {
      final cases =
          <
            String,
            ({
              List<int> initial,
              void Function(ListNotifier<int>) act,
              List<int> expected,
            })
          >{
            'operator []=': (
              initial: [1, 2, 3],
              act: (notifier) => notifier[1] = 9,
              expected: [1, 9, 3],
            ),
            'add': (
              initial: [1],
              act: (notifier) => notifier.add(2),
              expected: [1, 2],
            ),
            'addAll': (
              initial: [1],
              act: (notifier) => notifier.addAll([2, 3]),
              expected: [1, 2, 3],
            ),
            'insert': (
              initial: [1, 3],
              act: (notifier) => notifier.insert(1, 2),
              expected: [1, 2, 3],
            ),
            'insertAll': (
              initial: [1, 4],
              act: (notifier) => notifier.insertAll(1, [2, 3]),
              expected: [1, 2, 3, 4],
            ),
            'remove': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.remove(2),
              expected: [1, 3],
            ),
            'removeAt': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.removeAt(1),
              expected: [1, 3],
            ),
            'removeLast': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.removeLast(),
              expected: [1, 2],
            ),
            'removeRange': (
              initial: [1, 2, 3, 4],
              act: (notifier) => notifier.removeRange(1, 3),
              expected: [1, 4],
            ),
            'removeWhere': (
              initial: [1, 2, 3, 4],
              act: (notifier) => notifier.removeWhere((value) => value.isEven),
              expected: [1, 3],
            ),
            'retainWhere': (
              initial: [1, 2, 3, 4],
              act: (notifier) => notifier.retainWhere((value) => value.isEven),
              expected: [2, 4],
            ),
            'clear': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.clear(),
              expected: <int>[],
            ),
            'sort': (
              initial: [3, 1, 2],
              act: (notifier) => notifier.sort(),
              expected: [1, 2, 3],
            ),
            'shuffle': (
              initial: [1, 2, 3, 4, 5],
              act: (notifier) => notifier.shuffle(Random(1)),
              expected: [1, 2, 3, 4, 5],
            ),
            'fillRange': (
              initial: [0, 0, 0, 0],
              act: (notifier) => notifier.fillRange(1, 3, 9),
              expected: [0, 9, 9, 0],
            ),
            'replaceRange': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.replaceRange(1, 2, [8, 9]),
              expected: [1, 8, 9, 3],
            ),
            'setRange': (
              initial: [1, 2, 3, 4],
              act: (notifier) => notifier.setRange(1, 3, [9, 8]),
              expected: [1, 9, 8, 4],
            ),
            'setAll': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.setAll(1, [9, 8]),
              expected: [1, 9, 8],
            ),
            'length=': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.length = 2,
              expected: [1, 2],
            ),
            'first=': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.first = 9,
              expected: [9, 2, 3],
            ),
            'last=': (
              initial: [1, 2, 3],
              act: (notifier) => notifier.last = 9,
              expected: [1, 2, 9],
            ),
          };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = ListNotifier<int>(entry.value.initial);

          withProbe(notifier, (probe) {
            entry.value.act(notifier);
            expectSingleNotification(probe);
            if (entry.key == 'shuffle') {
              expect(notifier.value, unorderedEquals(entry.value.expected));
              expect(notifier.value.length, entry.value.expected.length);
            } else {
              expect(notifier.value, entry.value.expected);
            }
          });
        });
      }
    });

    group('eager callback boundaries notify exactly once', () {
      final cases = <String, Object? Function(ListNotifier<MutableUser>)>{
        'indexWhere': (notifier) => notifier.indexWhere((user) {
          user.name = 'index-where';
          return true;
        }),
        'lastIndexWhere': (notifier) => notifier.lastIndexWhere((user) {
          user.name = 'last-index-where';
          return true;
        }),
        'forEach': (notifier) {
          void rename(MutableUser user) {
            user.name = 'for-each';
          }

          return notifier.forEach(rename);
        },
        'reduce': (notifier) => notifier.reduce((previous, element) {
          previous.name = 'reduce';
          return previous;
        }),
        'fold': (notifier) => notifier.fold<int>(0, (total, user) {
          user.name = 'fold';
          return total + 1;
        }),
        'every': (notifier) => notifier.every((user) {
          user.name = 'every';
          return true;
        }),
        'any': (notifier) => notifier.any((user) {
          user.name = 'any';
          return true;
        }),
        'firstWhere': (notifier) => notifier.firstWhere((user) {
          user.name = 'first-where';
          return true;
        }),
        'lastWhere': (notifier) => notifier.lastWhere((user) {
          user.name = 'last-where';
          return true;
        }),
        'singleWhere': (notifier) => notifier.singleWhere((user) {
          user.name = 'single-where';
          return true;
        }),
      };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = entry.key == 'singleWhere'
              ? ListNotifier<MutableUser>([MutableUser('a')])
              : ListNotifier<MutableUser>([MutableUser('a'), MutableUser('b')]);

          withProbe(notifier, (probe) {
            entry.value(notifier);
            expectSingleNotification(probe);
            expect(
              notifier.value.any(
                (user) =>
                    user.name.contains('-') ||
                    user.name == entry.key.replaceAll('Where', '-where'),
              ),
              isTrue,
            );
          }, snapshot: () => notifier.value.map((user) => user.name).toList());
        });
      }
    });

    group('pure reads stay pure', () {
      final cases = <String, Object? Function(ListNotifier<int>)>{
        'contains': (notifier) => notifier.contains(2),
        'indexOf': (notifier) => notifier.indexOf(2),
        'lastIndexOf': (notifier) => notifier.lastIndexOf(2),
        'sublist': (notifier) => notifier.sublist(1),
        'getRange': (notifier) => notifier.getRange(0, 2).toList(),
        'toList': (notifier) => notifier.toList(),
        'toSet': (notifier) => notifier.toSet(),
        'asMap': (notifier) => notifier.asMap(),
        'elementAt': (notifier) => notifier.elementAt(1),
        'first': (notifier) => notifier.first,
        'last': (notifier) => notifier.last,
        'reversed': (notifier) => notifier.reversed.toList(),
        'followedBy': (notifier) => notifier.followedBy([4]).toList(),
        'map': (notifier) => notifier.map((value) => value * 2).toList(),
        'where': (notifier) => notifier.where((value) => value.isEven).toList(),
        'expand': (notifier) =>
            notifier.expand((value) => [value, value]).toList(),
        'whereType': (notifier) => notifier.whereType<int>().toList(),
        'take': (notifier) => notifier.take(2).toList(),
        'skip': (notifier) => notifier.skip(1).toList(),
        'takeWhile': (notifier) =>
            notifier.takeWhile((value) => value < 3).toList(),
        'skipWhile': (notifier) =>
            notifier.skipWhile((value) => value < 3).toList(),
        'cast': (notifier) => notifier.cast<int>(),
        'iterator': (notifier) {
          final iterator = notifier.iterator;
          iterator.moveNext();
          return iterator.current;
        },
        'length': (notifier) => notifier.length,
        'isEmpty': (notifier) => notifier.isEmpty,
        'isNotEmpty': (notifier) => notifier.isNotEmpty,
        'join': (notifier) => notifier.join(','),
      };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = ListNotifier<int>([1, 2, 3]);

          withProbe(notifier, (probe) {
            entry.value(notifier);
            expectNoNotification(probe);
          });
        });
      }

      test('single on single-item list stays pure', () {
        final notifier = ListNotifier<int>([1]);

        withProbe(notifier, (probe) {
          expect(notifier.single, 1);
          expectNoNotification(probe);
        });
      });
    });

    test('retained list views follow refreshes until the list is replaced', () {
      final notifier = ListNotifier([1, 2, 3]);
      var mapped = 0;
      final views = <String, (Iterable<int>, List<int>)>{
        'reversed': (notifier.reversed, [10, 8, 6]),
        'getRange': (notifier.getRange(1, 3), [8, 10]),
        'followedBy': (notifier.followedBy([0]), [6, 8, 10, 0]),
        'map': (
          notifier.map((value) {
            mapped++;
            return value * 2;
          }),
          [12, 16, 20],
        ),
        'where': (notifier.where((value) => value.isEven), [6, 8, 10]),
        'whereType': (notifier.whereType<int>(), [6, 8, 10]),
        'expand': (notifier.expand((value) => [value, 1]), [6, 1, 8, 1, 10, 1]),
        'take': (notifier.take(2), [6, 8]),
        'takeWhile': (notifier.takeWhile((value) => value < 9), [6, 8]),
        'skip': (notifier.skip(1), [8, 10]),
        'skipWhile': (notifier.skipWhile((value) => value < 9), [10]),
      };
      final indexed = notifier.asMap();

      notifier.add(4);
      notifier.setAll(0, [6, 8, 10]);
      notifier.removeLast();
      notifier.update(notifier.value);
      notifier.update([90]);
      notifier.add(91);
      expect(notifier.reversed, [91, 90]);

      withProbe(notifier, (probe) {
        expect(mapped, 0);
        for (final entry in views.entries) {
          expect(entry.value.$1.toList(), entry.value.$2, reason: entry.key);
        }
        expect(mapped, 3);
        expect(indexed, {0: 6, 1: 8, 2: 10});
        expect(() => indexed[0] = 0, throwsUnsupportedError);
        expectNoNotification(probe);
      });
    });

    test(
      'a retained range validates on creation and allows later shrinkage',
      () {
        final notifier = ListNotifier([1, 2, 3]);
        expect(() => notifier.getRange(1, 4), throwsRangeError);
        final range = notifier.getRange(1, 3);
        notifier.length = 1;
        expect(range, isEmpty);
        notifier.add(6);
        expect(range, [6]);
        notifier.value = [5, 0];
        expect(range, [6]);
      },
    );

    test('a wrapped read-only list view can become its own replacement', () {
      final notifier = ListNotifier([1, 2]);
      final reversed = notifier.reversed;
      final wrapped = UnmodifiableListView(reversed);
      withProbe(notifier, (probe) {
        notifier.value = wrapped;
        expect(notifier.value, same(wrapped));
        expect(notifier.length, 2);
        expect(notifier.first, 2);
        notifier.refresh();
        notifier.add(3);
        expect(notifier.value, [2, 1, 3]);
        expect(reversed, [2, 1]);
        expect(probe.count, 3);
      });
    });

    test('listeners can replace the refreshed list with a retained view', () {
      final notifier = ListNotifier([1]);
      final reversed = notifier.reversed;
      final observed = <List<int>>[];
      late Iterable<int> replacementView;
      notifier.addListener(() {
        observed.add(notifier.value.toList());
        if (observed.length == 1) {
          notifier.value = UnmodifiableListView(reversed);
        } else if (observed.length == 2) {
          replacementView = notifier.reversed;
        }
      });

      notifier.add(2);
      notifier.refresh();
      notifier.add(3);
      expect(observed, [
        [1, 2],
        [2, 1],
        [2, 1],
        [2, 1, 3],
      ]);
      expect(reversed, [2, 1]);
      expect(replacementView, [3, 1, 2]);
    });

    test(
      'retained list views already see writes while delivery is deferred',
      () {
        final notifier = _DeferredList([1]);
        final outgoing = notifier.reversed;
        final trace = <String>[];
        notifier.beforeDelivery = () {
          trace.add(
            'publish ${notifier.value.join()} / ${notifier.reversed.join()} / '
            '${outgoing.join()}',
          );
        };
        notifier.addListener(
          () => trace.add('deliver ${notifier.reversed.join()}'),
        );

        notifier.add(2);
        notifier.add(3);
        final wrapped = UnmodifiableListView(outgoing);
        notifier.value = wrapped;
        expect(notifier.value, same(wrapped));
        notifier.refresh();
        notifier.add(4);
        notifier.deliver();

        expect(trace, [
          'publish 12 / 21 / 21',
          'publish 123 / 321 / 321',
          'publish 321 / 123 / 321',
          'publish 321 / 123 / 321',
          'publish 3214 / 4123 / 321',
          'deliver 4123',
        ]);
      },
    );

    test('a subclass can intercept and decline a refresh assignment', () {
      final notifier = _FilteringList([1]);
      final before = notifier.value;
      final view = notifier.reversed;
      withProbe(notifier, (probe) {
        notifier.refresh();
        expect(notifier.assignments, 1);
        expect(notifier.value, same(before));
        expectNoNotification(probe);
        notifier.accept = true;
        notifier.refresh();
        notifier.add(2);
        expect(notifier.assignments, 3);
        expect(notifier.value, isNot(same(before)));
        expect(view, [2, 1]);
        expect(probe.count, 2);
      });
    });

    test('list casts share one value and can become the assigned value', () {
      final notifier = ListNotifier([1]);
      final view = notifier.cast<int>();
      withProbe(notifier, (probe) {
        notifier.value = view;
        expect(notifier.value, same(view));
        view.add(2);
        expect(notifier.value, [1, 2]);
        expect(probe.count, 1);
        notifier.refresh();
        view.add(3);
        expect(notifier.value, [1, 2]);
        expect(probe.count, 2);
        expect(() => notifier.cast<num>().add(2.5), throwsA(isA<TypeError>()));
      });

      final wrapped = UnmodifiableListView(notifier.cast<int>());
      notifier.value = wrapped;
      expect(notifier.value, same(wrapped));
      expect(notifier[0], 1);
      expect(() => notifier.add(3), throwsUnsupportedError);
    });

    test('join preserves its separator', () {
      final notifier = ListNotifier(['a', 'b']);
      expect(notifier.join(', '), 'a, b');
    });

    test('concurrent modification through forEach surfaces Dart errors', () {
      final notifier = ListNotifier<int>([1, 2, 3]);
      void addMarker(int _) => notifier.add(99);

      expect(
        () => notifier.forEach(addMarker),
        throwsA(isA<ConcurrentModificationError>()),
      );
    });

    test('listeners observe final state after a single mutate boundary', () {
      final notifier = ListNotifier<int>([1, 2, 3]);

      withProbe(notifier, (probe) {
        notifier.mutate((list) {
          list.add(4);
          list.removeAt(0);
          list.sort();
        });

        expect(notifier.value, [2, 3, 4]);
        expectSingleNotification(probe);
        expect(probe.snapshots.single, [2, 3, 4]);
      }, snapshot: () => List<int>.from(notifier.value));
    });
  });
}

class _DeferredList extends ListNotifier<int> {
  _DeferredList(super.initial);

  void Function()? beforeDelivery;

  @override
  void notifyListeners() => beforeDelivery?.call();

  void deliver() => super.notifyListeners();
}

class _FilteringList extends ListNotifier<int> {
  _FilteringList(super.initial);

  int assignments = 0;
  bool accept = false;

  @override
  set value(List<int> newValue) {
    assignments++;
    if (accept) super.value = newValue;
  }
}
