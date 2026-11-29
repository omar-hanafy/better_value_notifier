import 'dart:collection';

import 'package:better_value_notifier/better_value_notifier.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/mutable_models.dart';
import '../../helpers/notification_probe.dart';

void main() {
  group('MapNotifier contract', () {
    test('owns its initial map state', () {
      final source = <String, int>{'a': 1};
      final notifier = MapNotifier<String, int>(source);

      source['b'] = 2;

      expect(notifier.value, {'a': 1});
    });

    test('nested and deep mutation require refresh or replace', () {
      final notifier = MapNotifier<String, MutableUser>({
        'a': MutableUser('alpha'),
      });

      withProbe(notifier, (probe) {
        notifier['a']!.name = 'changed';
        expectNoNotification(probe);

        notifier.refresh();
        expectSingleNotification(probe);
      });

      final backing = notifier.value;
      backing['a']!.name = 'updated';

      withProbe(notifier, (probe) {
        notifier.replace(backing);
        expectSingleNotification(probe);
        expect(notifier['a']!.name, 'updated');
        expect(identical(notifier.value, backing), isFalse);
      });
    });

    test(
      'refresh creates a new map identity and replace with a new map notifies once',
      () {
        final notifier = MapNotifier<String, int>({'a': 1});
        final beforeRefresh = notifier.value;

        withProbe(notifier, (probe) {
          notifier.refresh();
          expectSingleNotification(probe);
          expect(identical(notifier.value, beforeRefresh), isFalse);
        });

        withProbe(notifier, (probe) {
          notifier.replace({'b': 2});
          expectSingleNotification(probe);
          expect(notifier.value, {'b': 2});
        });
      },
    );

    test('mutate notifies once and returns the callback result', () {
      final notifier = MapNotifier<String, int>({'a': 1, 'b': 2});

      withProbe(notifier, (probe) {
        final removed = notifier.mutate((map) {
          map['c'] = 3;
          return map.remove('a');
        });

        expect(removed, 1);
        expect(notifier.value, {'b': 2, 'c': 3});
        expectSingleNotification(probe);
        expect(probe.snapshots.single, {'b': 2, 'c': 3});
      }, snapshot: () => Map<String, int>.from(notifier.value));
    });

    test('mutate notifies even when nothing changes', () {
      final notifier = MapNotifier<String, int>({'a': 1});

      withProbe(notifier, (probe) {
        notifier.mutate((map) => map.containsKey('a'));
        expectSingleNotification(probe);
      });
    });

    group('explicit mutators notify exactly once', () {
      final cases =
          <
            String,
            ({
              Map<String, int> initial,
              void Function(MapNotifier<String, int>) act,
              Map<String, int> expected,
            })
          >{
            'operator []=': (
              initial: {'a': 1},
              act: (notifier) => notifier['b'] = 2,
              expected: {'a': 1, 'b': 2},
            ),
            'addAll': (
              initial: {'a': 1},
              act: (notifier) => notifier.addAll({'b': 2}),
              expected: {'a': 1, 'b': 2},
            ),
            'addEntries': (
              initial: {'a': 1},
              act: (notifier) => notifier.addEntries([const MapEntry('b', 2)]),
              expected: {'a': 1, 'b': 2},
            ),
            'putIfAbsent': (
              initial: {'a': 1},
              act: (notifier) => notifier.putIfAbsent('b', () => 2),
              expected: {'a': 1, 'b': 2},
            ),
            'update': (
              initial: {'a': 1},
              act: (notifier) => notifier.update('a', (value) => value + 1),
              expected: {'a': 2},
            ),
            'updateAll': (
              initial: {'a': 1, 'b': 2},
              act: (notifier) => notifier.updateAll((key, value) => value * 2),
              expected: {'a': 2, 'b': 4},
            ),
            'remove': (
              initial: {'a': 1, 'b': 2},
              act: (notifier) => notifier.remove('a'),
              expected: {'b': 2},
            ),
            'removeWhere': (
              initial: {'a': 1, 'b': 2},
              act: (notifier) =>
                  notifier.removeWhere((key, value) => value.isEven),
              expected: {'a': 1},
            ),
            'clear': (
              initial: {'a': 1},
              act: (notifier) => notifier.clear(),
              expected: <String, int>{},
            ),
          };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = MapNotifier<String, int>(entry.value.initial);

          withProbe(notifier, (probe) {
            entry.value.act(notifier);
            expect(notifier.value, entry.value.expected);
            expectSingleNotification(probe);
          });
        });
      }
    });

    group('eager callback boundaries notify exactly once', () {
      test('forEach refreshes after callback-based inner mutation', () {
        final notifier = MapNotifier<String, MutableUser>({
          'a': MutableUser('alpha'),
          'b': MutableUser('beta'),
        });

        withProbe(
          notifier,
          (probe) {
            notifier.forEach((key, user) {
              if (key == 'a') {
                user.name = 'changed';
              }
            });

            expectSingleNotification(probe);
            expect(notifier['a']!.name, 'changed');
          },
          snapshot: () =>
              notifier.value.map((key, user) => MapEntry(key, user.name)),
        );
      });

      test('map refreshes after callback-based inner mutation', () {
        final notifier = MapNotifier<String, MutableUser>({
          'a': MutableUser('alpha'),
          'b': MutableUser('beta'),
        });

        withProbe(
          notifier,
          (probe) {
            final mapped = notifier.map<String, String>((key, user) {
              if (key == 'b') {
                user.name = 'mapped';
              }
              return MapEntry(key, user.name);
            });

            expect(mapped, {'a': 'alpha', 'b': 'mapped'});
            expectSingleNotification(probe);
            expect(notifier['b']!.name, 'mapped');
          },
          snapshot: () =>
              notifier.value.map((key, user) => MapEntry(key, user.name)),
        );
      });
    });

    group('pure reads stay pure', () {
      final cases = <String, Object? Function(MapNotifier<String, int>)>{
        'containsKey': (notifier) => notifier.containsKey('a'),
        'containsValue': (notifier) => notifier.containsValue(1),
        'operator []': (notifier) => notifier['a'],
        'entries': (notifier) => notifier.entries.toList(),
        'keys': (notifier) => notifier.keys.toList(),
        'values': (notifier) => notifier.values.toList(),
        'length': (notifier) => notifier.length,
        'isEmpty': (notifier) => notifier.isEmpty,
        'isNotEmpty': (notifier) => notifier.isNotEmpty,
        'cast': (notifier) => notifier.cast<String, int>(),
        'isEqual': (notifier) => notifier.isEqual({'a': 1, 'b': 2}),
      };

      for (final entry in cases.entries) {
        test(entry.key, () {
          final notifier = MapNotifier<String, int>({'a': 1, 'b': 2});

          withProbe(notifier, (probe) {
            entry.value(notifier);
            expectNoNotification(probe);
          });
        });
      }
    });

    test('retained map views follow refreshes until the map is replaced', () {
      final notifier = MapNotifier<String, int>({'a': 1});
      final keys = notifier.keys;
      final values = notifier.values;
      final entries = notifier.entries;
      notifier['b'] = 2;
      notifier.remove('a');
      notifier['c'] = 3;
      notifier.remove('b');
      notifier.replace(notifier.value);
      notifier.replace({'new': 4});
      expect(notifier.keys, ['new']);

      withProbe(notifier, (probe) {
        expect(keys, ['c']);
        expect(values, [3]);
        expect(Map.fromEntries(entries), {'c': 3});
        expectNoNotification(probe);
      });
    });

    test('retained keys use the current map key equality', () {
      final key = HashMutableUser('same');
      final other = HashMutableUser('same');
      final notifier = MapNotifier<HashMutableUser, int>({key: 1});
      final keys = notifier.keys;
      expect(keys.contains(other), isTrue);

      notifier.value = Map<HashMutableUser, int>.identity()..[key] = 2;
      final identityKeys = notifier.keys;
      expect(identityKeys.length, 1);
      expect(identityKeys.contains(key), isTrue);
      expect(identityKeys.contains(other), isFalse);
      expect(keys.contains(other), isTrue);
    });

    test('an equal assignment keeps views attached to the accepted value', () {
      final notifier = MapNotifier<String, int>({});
      final accepted = _EqualMap({'a': 1});
      notifier.value = accepted;
      final keys = notifier.keys;
      withProbe(notifier, (probe) {
        notifier.value = _EqualMap({'b': 2});
        expect(notifier.value, same(accepted));
        expectNoNotification(probe);
        notifier['c'] = 3;
        notifier['d'] = 4;
        expect(keys, ['a', 'c', 'd']);
        expect(probe.count, 2);
      });
    });

    test('a wrapped read-only map view can become its own replacement', () {
      final notifier = MapNotifier({4: 10, 7: 20});
      final values = notifier.values;
      final wrapped = UnmodifiableListView(values).asMap();
      withProbe(notifier, (probe) {
        notifier.value = wrapped;
        expect(notifier.value, same(wrapped));
        expect(notifier.length, 2);
        expect(notifier[0], 10);
        notifier.refresh();
        notifier[2] = 30;
        expect(notifier.value, {0: 10, 1: 20, 2: 30});
        expect(values, [10, 20]);
        expect(probe.count, 3);
      });
    });

    test('map views agree before and after super.notifyListeners', () {
      final notifier = _InspectingMap({'a': 1});
      final outgoing = notifier.keys;
      final trace = <String>[];
      void read(String phase) => trace.add(
        '$phase ${notifier.value.keys.join()} / ${notifier.keys.join()} / '
        '${outgoing.join()}',
      );
      notifier.beforeDelivery = () => read('before');
      notifier.addListener(() => read('listener'));

      notifier['b'] = 2;
      notifier.value = {'c': 3};
      notifier['d'] = 4;

      expect(trace, [
        'before ab / ab / ab',
        'listener ab / ab / ab',
        'before c / c / ab',
        'listener c / c / ab',
        'before cd / cd / ab',
        'listener cd / cd / ab',
      ]);
    });

    test('a normalizing setter notifies once for both write and refresh', () {
      final notifier = _AccessorMap(normalize: true);
      notifier.value = {1: 1};
      final trace = <List<int>>[];
      notifier.addListener(() => trace.add(notifier.value.values.toList()));

      notifier.value = {1: 1};
      notifier[2] = 2;
      notifier.refresh();

      expect(trace, [
        [1, 2],
        [1, 2],
      ]);
    });

    test('a forwarded existing backing can decline a refresh', () {
      final notifier = _GuardedMap({1: 1});
      final before = notifier.value;
      withProbe(notifier, (probe) {
        notifier.refresh();
        expect(notifier.value, same(before));
        expectNoNotification(probe);

        notifier.accept = true;
        notifier.refresh();
        expect(notifier.value, isNot(same(before)));
        expectSingleNotification(probe);
        notifier[2] = 2;
        expect(notifier.keys, [1, 2]);
        expect(probe.count, 2);
      });
    });

    for (final (name, project, normalize) in [
      ('ordinary', false, false),
      ('wrapping getter', true, false),
      ('normalizing setter', false, true),
      ('both accessors', true, true),
    ]) {
      test(
        '$name preserves retained projections across the operation sequence',
        () {
          final notifier = _AccessorMap(project: project, normalize: normalize);
          notifier.value = {10: 1};
          expect(notifier.getterReads, 0);
          final keys = notifier.keys;
          final unreadValues = notifier.values;
          final listenerReads = <List<int>>[];
          notifier.addListener(() {
            listenerReads.add(notifier.keys.toList());
            if (listenerReads.length == 1) {
              notifier.value = notifier.stored;
              notifier[30] = 3;
            }
          });

          notifier[20] = 2;
          notifier.refresh();
          expect(keys, [10, 20, 30]);
          expect(listenerReads, [
            [10, 20],
            [10, 20, 30],
            [10, 20, 30],
          ]);

          notifier.holdNotifications = true;
          notifier[40] = 4;
          notifier[50] = 5;
          final replacement = UnmodifiableListView(unreadValues).asMap();
          notifier.value = replacement;
          notifier.refresh();
          notifier[9] = 6;
          notifier.deliver();

          expect(listenerReads.last, [0, 1, 2, 3, 4, 9]);
          expect(listenerReads, hasLength(4));
          final readsAtDeparture = notifier.getterReads;
          expect(keys, [10, 20, 30, 40, 50]);
          expect(unreadValues, [1, 2, 3, 4, 5]);
          expect(notifier.getterReads, readsAtDeparture);
        },
      );
    }

    test('retained keys keep the outgoing filtered getter projection', () {
      final notifier = _FilteredMapNotifier({1: 1, -1: 99});
      final keys = notifier.keys;
      expect(keys, [1]);
      notifier[2] = 2;
      notifier[3] = 3;
      notifier.value = {4: 4, -2: 99};
      expect(notifier.keys, [4]);
      expect(keys, [1, 2, 3]);
    });

    for (final clearBefore in [true, false]) {
      final order = clearBefore ? 'before' : 'after';
      test(
        'memoized getter cleared $order super keeps each replacement visible',
        () {
          final notifier = _MemoizedMap(clearBefore: clearBefore);
          final outgoing = notifier.keys;
          final listenerKeys = <List<int>>[];
          notifier.addListener(
            () => listenerKeys.add(notifier.value.keys.toList()),
          );
          final before = notifier.getterReads;

          notifier.value = {2: 2};

          final readsAtReturn = notifier.getterReads - before;
          expect(outgoing, [1]);
          expect(notifier.value.keys, [2]);
          expect(notifier.keys, [2]);
          expect(
            listenerKeys,
            clearBefore
                ? [
                    [2],
                  ]
                : [
                    [1],
                  ],
          );
          expect(readsAtReturn, 1);
        },
      );

      test(
        'unread projection survives writes with cache cleared $order super',
        () {
          final notifier = _MemoizedMap(clearBefore: clearBefore);
          final outgoing = notifier.keys;
          notifier[2] = 2;
          notifier[3] = 3;
          final before = notifier.getterReads;

          notifier.value = {8: 8};

          expect(notifier.getterReads, before);
          expect(outgoing, [1, 2, 3]);
          expect(notifier.keys, [8]);
        },
      );
    }

    test(
      'copying a replacement built from outgoing views keeps the new cache',
      () {
        final notifier = _MemoizedMap(clearBefore: true);
        final outgoing = notifier.values;
        final replacement = UnmodifiableListView(outgoing).asMap();
        notifier.normalizeNext = Map<int, int>.of;

        notifier.value = replacement;

        expect(notifier.value.keys, [0]);
        expect(outgoing, [1]);
      },
    );

    test(
      'nested replacement retains the projection of the accepted refresh',
      () {
        final notifier = _MemoizedMap(clearBefore: true);
        final outgoing = notifier.keys;
        var notifications = 0;
        notifier.addListener(() {
          notifications++;
          if (notifications == 1) notifier.value = {9: 9};
        });

        notifier.normalizeNext = (map) => {...map, 3: 3};
        notifier[2] = 2;

        expect(notifications, 2);
        expect(outgoing, [1, 2, 3]);
        expect(notifier.keys, [9]);
      },
    );

    test('map casts share one value and can become the assigned value', () {
      final notifier = MapNotifier({'a': 1});
      final view = notifier.cast<String, int>();
      withProbe(notifier, (probe) {
        notifier.value = view;
        expect(notifier.value, same(view));
        view.addEntries([const MapEntry('b', 2), const MapEntry('c', 3)]);
        expect(notifier.value, {'a': 1, 'b': 2, 'c': 3});
        expect(probe.count, 1);
        notifier.refresh();
        view.clear();
        expect(notifier.value, {'a': 1, 'b': 2, 'c': 3});
        expect(probe.count, 2);
        final wider = notifier.cast<Object, num>();
        expect(() => wider[7] = 8, throwsA(isA<TypeError>()));
        expect(() => wider['d'] = 1.5, throwsA(isA<TypeError>()));
      });
    });

    test('nested collection mutation requires explicit refresh', () {
      final notifier = MapNotifier<String, List<int>>({
        'a': [1, 2],
      });

      withProbe(notifier, (probe) {
        notifier['a']!.add(3);
        expectNoNotification(probe);

        notifier.refresh();
        expectSingleNotification(probe);
      });
    });

    test('listeners observe the final state after mutate', () {
      final notifier = MapNotifier<String, int>({'a': 1, 'b': 2});

      withProbe(notifier, (probe) {
        notifier.mutate((map) {
          map['c'] = 3;
          map.remove('a');
        });

        expect(notifier.value, {'b': 2, 'c': 3});
        expectSingleNotification(probe);
        expect(probe.snapshots.single, {'b': 2, 'c': 3});
      }, snapshot: () => Map<String, int>.from(notifier.value));
    });

    test('concurrent modification through forEach surfaces Dart errors', () {
      final notifier = MapNotifier<String, int>({'a': 1, 'b': 2});

      expect(
        () => notifier.forEach((key, value) {
          notifier.remove(key);
        }),
        throwsA(isA<ConcurrentModificationError>()),
      );
    });
  });
}

class _EqualMap<K, V> extends MapView<K, V> {
  _EqualMap(super.map);

  @override
  bool operator ==(Object other) => other is _EqualMap<K, V>;

  @override
  int get hashCode => 0;
}

class _InspectingMap extends MapNotifier<String, int> {
  _InspectingMap(super.initial);

  void Function()? beforeDelivery;

  @override
  void notifyListeners() {
    beforeDelivery?.call();
    super.notifyListeners();
  }
}

class _AccessorMap extends MapNotifier<int, int> {
  _AccessorMap({this.project = false, this.normalize = false}) : super({});

  final bool project;
  final bool normalize;
  int getterReads = 0;
  bool holdNotifications = false;

  Map<int, int> get stored => super.value;

  @override
  Map<int, int> get value {
    getterReads++;
    return project ? MapView(super.value) : super.value;
  }

  @override
  set value(Map<int, int> next) {
    super.value = normalize ? _ContentsEqualMap(next) : next;
  }

  @override
  void notifyListeners() {
    if (!holdNotifications) super.notifyListeners();
  }

  void deliver() => super.notifyListeners();
}

class _ContentsEqualMap extends MapView<int, int> {
  _ContentsEqualMap(super.map);

  @override
  bool operator ==(Object other) =>
      other is Map<int, int> && mapEquals(this, other);

  @override
  int get hashCode => 0;
}

class _FilteredMapNotifier extends MapNotifier<int, int> {
  _FilteredMapNotifier(super.initial);

  @override
  Map<int, int> get value => _PositiveKeys(super.value);
}

class _PositiveKeys extends MapBase<int, int> {
  _PositiveKeys(this._map);

  final Map<int, int> _map;

  @override
  Iterable<int> get keys => _map.keys.where((key) => key > 0);

  @override
  int? operator [](Object? key) => key is int && key > 0 ? _map[key] : null;

  @override
  void operator []=(int key, int value) => _map[key] = value;

  @override
  int? remove(Object? key) => _map.remove(key);

  @override
  void clear() => _map.clear();
}

class _GuardedMap extends MapNotifier<int, int> {
  _GuardedMap(super.initial);

  bool accept = false;

  @override
  set value(Map<int, int> next) {
    final existing = super.value;
    super.value = existing;
    if (accept) super.value = _ContentsEqualMap(next);
  }
}

class _MemoizedMap extends MapNotifier<int, int> {
  _MemoizedMap({required this.clearBefore}) : super({1: 1});

  final bool clearBefore;
  Map<int, int>? _cached;
  Map<int, int> Function(Map<int, int>)? normalizeNext;
  int getterReads = 0;

  @override
  Map<int, int> get value {
    getterReads++;
    return _cached ??= MapView(super.value);
  }

  @override
  set value(Map<int, int> next) {
    final normalize = normalizeNext;
    normalizeNext = null;
    if (clearBefore) _cached = null;
    super.value = normalize?.call(next) ?? next;
    if (!clearBefore) _cached = null;
  }
}
