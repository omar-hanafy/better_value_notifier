import 'dart:collection';

import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/mutable_models.dart';
import '../../helpers/notification_probe.dart';

void main() {
  group('SetNotifier contract', () {
    test('owns its initial set state', () {
      final source = <int>{1, 2};
      final notifier = SetNotifier<int>(source);

      source.add(3);

      expect(notifier.value, {1, 2});
    });

    test('unmodifiable sets stay read-only until replaced', () {
      final notifier = SetNotifier.unmodifiable({1, 2});
      final before = notifier.value;
      withProbe(notifier, (probe) {
        expect(notifier.every((v) => v > 0), isTrue);
        expect(notifier.value, isNot(same(before)));
        expect(() => notifier.add(3), throwsUnsupportedError);
        notifier.update(notifier.value);
        expect(() => notifier.value.remove(1), throwsUnsupportedError);
        expect(probe.count, 2);
      });

      final assigned = {3};
      notifier.value = assigned;
      expect(notifier.value, same(assigned));
      notifier.refresh();
      notifier.add(4);
      expect(notifier.value, {3, 4});
      expect(assigned, {3});
    });

    test(
      'castFrom retains the source and its set factory until replacement',
      () {
        final source = <int>{1};
        var copies = 0;
        Set<R> newSet<R>() {
          copies++;
          return <R>{};
        }

        final notifier = SetNotifier.castFrom<int, num>(source, newSet: newSet);
        final before = notifier.value;
        withProbe(notifier, (probe) {
          notifier.add(2);
          expect(notifier.value, isNot(same(before)));
          source.add(3);
          expect(notifier.value, {1, 2, 3});
          notifier.refresh();
          notifier.add(4);
          expect(source, {1, 2, 3, 4});
          expect(() => notifier.add(1.5), throwsA(isA<TypeError>()));
          final beforeCopy = copies;
          final copied = notifier.toSet();
          expect(copies, beforeCopy + 1);
          expect(copied, {1, 2, 3, 4});
          expect(probe.count, 3);
        });

        notifier.update({1.5});
        notifier.refresh();
        notifier.add(2.5);
        expect(notifier.value, {1.5, 2.5});
        expect(source, {1, 2, 3, 4});
      },
    );

    test('deep mutation requires refresh or update', () {
      final notifier = SetNotifier<MutableUser>({MutableUser('alpha')});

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
      'refresh creates a new set identity and update with a new set notifies once',
      () {
        final notifier = SetNotifier<int>({1, 2, 3});
        final beforeRefresh = notifier.value;

        withProbe(notifier, (probe) {
          notifier.refresh();
          expectSingleNotification(probe);
          expect(identical(notifier.value, beforeRefresh), isFalse);
        });

        withProbe(notifier, (probe) {
          notifier.update({4, 5});
          expectSingleNotification(probe);
          expect(notifier.value, {4, 5});
        });
      },
    );

    test('mutate notifies once and returns the callback result', () {
      final notifier = SetNotifier<int>({1, 2, 3});

      withProbe(notifier, (probe) {
        final result = notifier.mutate((set) {
          set.add(4);
          set.remove(1);
          return set.contains(4);
        });

        expect(result, isTrue);
        expect(notifier.value, {2, 3, 4});
        expectSingleNotification(probe);
        expect(probe.snapshots.single, {2, 3, 4});
      }, snapshot: () => Set<int>.from(notifier.value));
    });

    test('mutate notifies even when nothing changes', () {
      final notifier = SetNotifier<int>({1, 2});

      withProbe(notifier, (probe) {
        notifier.mutate((set) => set.contains(1));
        expectSingleNotification(probe);
      });
    });

    group('explicit mutators notify exactly once', () {
      final cases =
          <
            String,
            ({
              Set<int> initial,
              void Function(SetNotifier<int>) act,
              Set<int> expected,
            })
          >{
            'add': (
              initial: {1, 2},
              act: (notifier) => notifier.add(3),
              expected: {1, 2, 3},
            ),
            'addAll': (
              initial: {1, 2},
              act: (notifier) => notifier.addAll({3, 4}),
              expected: {1, 2, 3, 4},
            ),
            'remove': (
              initial: {1, 2},
              act: (notifier) => notifier.remove(1),
              expected: {2},
            ),
            'removeAll': (
              initial: {1, 2, 3},
              act: (notifier) => notifier.removeAll({1, 3}),
              expected: {2},
            ),
            'removeWhere': (
              initial: {1, 2, 3},
              act: (notifier) => notifier.removeWhere((value) => value.isEven),
              expected: {1, 3},
            ),
            'retainAll': (
              initial: {1, 2, 3},
              act: (notifier) => notifier.retainAll({2, 3, 4}),
              expected: {2, 3},
            ),
            'retainWhere': (
              initial: {1, 2, 3},
              act: (notifier) => notifier.retainWhere((value) => value.isOdd),
              expected: {1, 3},
            ),
            'clear': (
              initial: {1, 2},
              act: (notifier) => notifier.clear(),
              expected: <int>{},
            ),
          };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = SetNotifier<int>(entry.value.initial);

          withProbe(notifier, (probe) {
            entry.value.act(notifier);
            expect(notifier.value, entry.value.expected);
            expectSingleNotification(probe);
          });
        });
      }
    });

    group('eager callback boundaries notify exactly once', () {
      final cases = <String, Object? Function(SetNotifier<MutableUser>)>{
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
              ? SetNotifier<MutableUser>({MutableUser('alpha')})
              : SetNotifier<MutableUser>({
                  MutableUser('alpha'),
                  MutableUser('beta'),
                });

          withProbe(notifier, (probe) {
            entry.value(notifier);
            expectSingleNotification(probe);
            expect(
              notifier.value.any(
                (user) => user.name.contains('-') || user.name == entry.key,
              ),
              isTrue,
            );
          }, snapshot: () => notifier.value.map((user) => user.name).toSet());
        });
      }
    });

    group('pure reads stay pure', () {
      final cases = <String, Object? Function(SetNotifier<int>)>{
        'contains': (notifier) => notifier.contains(1),
        'containsAll': (notifier) => notifier.containsAll({1, 2}),
        'difference': (notifier) => notifier.difference({1}),
        'intersection': (notifier) => notifier.intersection({1, 9}),
        'union': (notifier) => notifier.union({4}),
        'lookup': (notifier) => notifier.lookup(1),
        'toList': (notifier) => notifier.toList(),
        'toSet': (notifier) => notifier.toSet(),
        'length': (notifier) => notifier.length,
        'isEmpty': (notifier) => notifier.isEmpty,
        'isNotEmpty': (notifier) => notifier.isNotEmpty,
        'where': (notifier) => notifier.where((value) => value.isEven).toList(),
        'map': (notifier) => notifier.map((value) => value * 2).toList(),
        'expand': (notifier) =>
            notifier.expand((value) => [value, value]).toList(),
        'whereType': (notifier) => notifier.whereType<int>().toList(),
        'takeWhile': (notifier) =>
            notifier.takeWhile((value) => value < 3).toList(),
        'skipWhile': (notifier) =>
            notifier.skipWhile((value) => value < 2).toList(),
        'join': (notifier) => notifier.join(','),
        'take': (notifier) => notifier.take(2).toList(),
        'skip': (notifier) => notifier.skip(1).toList(),
        'cast': (notifier) => notifier.cast<int>(),
        'iterator': (notifier) {
          final iterator = notifier.iterator;
          iterator.moveNext();
          return iterator.current;
        },
        'first': (notifier) => notifier.first,
        'last': (notifier) => notifier.last,
        'single': (notifier) => SetNotifier<int>({1}).single,
        'elementAt': (notifier) => notifier.elementAt(1),
      };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = SetNotifier<int>({1, 2, 3});

          withProbe(notifier, (probe) {
            entry.value(notifier);
            expectNoNotification(probe);
          });
        });
      }
    });

    test('retained set views follow refreshes until the set is replaced', () {
      final notifier = SetNotifier({1, 2});
      final views = <String, (Iterable<int>, List<int>)>{
        'followedBy': (notifier.followedBy([0]), [6, 8, 10, 0]),
        'map': (notifier.map((value) => value * 2), [12, 16, 20]),
        'where': (notifier.where((value) => value.isEven), [6, 8, 10]),
        'whereType': (notifier.whereType<int>(), [6, 8, 10]),
        'expand': (notifier.expand((value) => [value, 1]), [6, 1, 8, 1, 10, 1]),
        'take': (notifier.take(2), [6, 8]),
        'takeWhile': (notifier.takeWhile((value) => value < 9), [6, 8]),
        'skip': (notifier.skip(1), [8, 10]),
        'skipWhile': (notifier.skipWhile((value) => value < 9), [10]),
      };
      notifier.clear();
      notifier.add(6);
      notifier.addAll({8, 10});
      notifier.update(notifier.value);
      notifier.update({90});
      notifier.add(91);
      expect(notifier.whereType<int>(), [90, 91]);
      withProbe(notifier, (probe) {
        for (final entry in views.entries) {
          expect(entry.value.$1.toList(), entry.value.$2, reason: entry.key);
        }
        expectNoNotification(probe);
      });
    });

    test('a wrapped read-only set view can become its own replacement', () {
      final notifier = SetNotifier({1, 2, 3});
      final even = notifier.where((v) => v.isEven);
      final wrapped = _ReadOnlySet(even);
      withProbe(notifier, (probe) {
        notifier.value = wrapped;
        expect(notifier.value, same(wrapped));
        expect(notifier.length, 1);
        expect(notifier.single, 2);
        notifier.refresh();
        notifier.add(4);
        expect(notifier.value, {2, 4});
        expect(even, [2]);
        expect(probe.count, 3);
      });
    });

    test('fresh set views use the new backing without listener delivery', () {
      final notifier = _SilentSet({1});
      final outgoing = notifier.whereType<int>();
      notifier.add(2);
      notifier.add(3);
      notifier.value = _ReadOnlySet(outgoing);
      expect(notifier.value.toList(), [1, 2, 3]);
      final incoming = notifier.whereType<int>();
      notifier.refresh();
      notifier.add(4);
      expect(outgoing, [1, 2, 3]);
      expect(incoming, [1, 2, 3, 4]);
    });

    test(
      'contents-equal sets publish fresh snapshots and notify once per refresh',
      () {
        final notifier = SetNotifier<int>({});
        final original = _ContentsEqualSet({1});
        notifier.value = original;
        final view = notifier.whereType<int>();
        final trace = <List<int>>[];
        final snapshots = <Set<int>>[];

        notifier.addListener(() {
          snapshots.add(notifier.value);
          trace.add(view.toList());
          if (trace.length == 1) {
            notifier.value = snapshots.last;
            notifier.add(3);
          }
        });

        notifier.value = _ContentsEqualSet({1});
        expect(notifier.value, same(original));
        expect(trace, isEmpty);
        notifier.add(2);
        notifier.refresh();

        expect(trace, [
          [1, 2],
          [1, 2, 3],
          [1, 2, 3],
        ]);
        expect(snapshots[0], isNot(same(original)));
        expect(snapshots[1], isNot(same(snapshots[0])));
        expect(snapshots[2], isNot(same(snapshots[1])));
        expect(original, {1, 2});
      },
    );

    test('set casts share one value and can become the assigned value', () {
      final notifier = SetNotifier({1});
      final view = notifier.cast<int>();
      withProbe(notifier, (probe) {
        notifier.value = view;
        expect(notifier.value, same(view));
        view.add(2);
        expect(notifier.value, {1, 2});
        expect(probe.count, 1);
        notifier.refresh();
        view.add(3);
        expect(notifier.value, {1, 2});
        expect(probe.count, 2);
        expect(() => notifier.cast<num>().add(2.5), throwsA(isA<TypeError>()));
      });
    });

    test('hash-based element mutation is unsafe even after refresh', () {
      final user = HashMutableUser('alpha');
      final notifier = SetNotifier<HashMutableUser>({user});

      expect(notifier.contains(user), isTrue);

      user.name = 'beta';

      expect(notifier.contains(user), isFalse);

      notifier.refresh();

      expect(notifier.contains(user), isFalse);
    });

    test('concurrent modification through forEach surfaces Dart errors', () {
      final notifier = SetNotifier<int>({1, 2, 3});
      void addMarker(int _) => notifier.add(99);

      expect(
        () => notifier.forEach(addMarker),
        throwsA(isA<ConcurrentModificationError>()),
      );
    });

    test('listeners observe final state after mutate', () {
      final notifier = SetNotifier<int>({1, 2, 3});

      withProbe(notifier, (probe) {
        notifier.mutate((set) {
          set.remove(1);
          set.add(4);
        });

        expect(notifier.value, {2, 3, 4});
        expectSingleNotification(probe);
        expect(probe.snapshots.single, {2, 3, 4});
      }, snapshot: () => Set<int>.from(notifier.value));
    });
  });
}

class _ReadOnlySet<E> extends SetBase<E> {
  _ReadOnlySet(this._elements);

  final Iterable<E> _elements;

  @override
  int get length => _elements.length;

  @override
  Iterator<E> get iterator => _elements.iterator;

  @override
  bool contains(Object? element) => _elements.contains(element);

  @override
  E? lookup(Object? object) => _elements.toSet().lookup(object);

  @override
  Set<E> toSet() => _elements.toSet();

  @override
  bool add(E value) => throw UnsupportedError('Read-only set');

  @override
  bool remove(Object? value) => throw UnsupportedError('Read-only set');
}

class _SilentSet extends SetNotifier<int> {
  _SilentSet(super.initial);

  @override
  void notifyListeners() {}
}

class _ContentsEqualSet<E> extends SetBase<E> {
  _ContentsEqualSet(this._values);

  final Set<E> _values;

  @override
  int get length => _values.length;

  @override
  Iterator<E> get iterator => _values.iterator;

  @override
  bool add(E value) => _values.add(value);

  @override
  bool remove(Object? value) => _values.remove(value);

  @override
  bool contains(Object? element) => _values.contains(element);

  @override
  E? lookup(Object? object) => _values.lookup(object);

  @override
  Set<E> toSet() => _values.toSet();

  @override
  bool operator ==(Object other) =>
      other is Set<E> && length == other.length && _values.containsAll(other);

  @override
  int get hashCode => Object.hashAllUnordered(_values);
}
