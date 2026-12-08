import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucky_round/data/models.dart';
import 'package:lucky_round/features/spin/spin_engine.dart';

List<WheelItem> items(List<int> weights) => [
      for (var i = 0; i < weights.length; i++) WheelItem(id: '$i', label: 'L$i', color: 0xFF000000, weight: weights[i]),
    ];

void main() {
  test('weighted pick follows the weights', () {
    final e = SpinEngine(Random(42));
    final list = items([1, 3]);
    var heavy = 0;
    for (var i = 0; i < 4000; i++) {
      if (e.pickIndex(list) == 1) heavy++;
    }
    expect(heavy / 4000, closeTo(0.75, 0.03));
  });

  test('pickMany returns distinct items', () {
    final e = SpinEngine(Random(1));
    final list = items([1, 1, 1, 1, 1]);
    for (var i = 0; i < 50; i++) {
      final picks = e.pickMany(list, 3);
      expect(picks.length, 3);
      expect(picks.map((p) => p.id).toSet().length, 3);
    }
    expect(e.pickMany(list, 99).length, 5);
  });

  test('teams are random, complete and balanced (sizes differ by ≤ 1)', () {
    final e = SpinEngine(Random(7));
    final list = items(List.filled(11, 1));
    for (final n in [2, 3, 4, 5, 6]) {
      final teams = e.teams(list, n);
      expect(teams.length, n);
      expect(teams.expand((t) => t).map((i) => i.id).toSet().length, 11);
      final sizes = teams.map((t) => t.length);
      expect(sizes.reduce(max) - sizes.reduce(min), lessThanOrEqualTo(1));
    }
  });

  test('the wheel always stops on the picked segment (various weights and start angles)', () {
    final rnd = Random(3);
    final e = SpinEngine(Random(9));
    for (var round = 0; round < 300; round++) {
      final n = 2 + rnd.nextInt(12);
      final list = items(List.generate(n, (_) => 1 + rnd.nextInt(10)));
      final index = rnd.nextInt(n);
      final start = rnd.nextDouble() * 50;
      final target = e.targetAngle(items: list, index: index, currentAngle: start);
      expect(target - start, greaterThan(2 * pi * 2), reason: 'spins at least 2 full turns');
      expect(SpinEngine.indexAt(list, target), index, reason: 'round $round');
    }
  });

  test('indexAt at rest: segment 0 starts at the top and runs clockwise', () {
    final list = items([1, 1, 1, 1]);
    expect(SpinEngine.indexAt(list, 0.0001), 3, reason: 'just after rotating clockwise, the last segment arrives under the pointer');
    expect(SpinEngine.indexAt(list, -0.1), 0);
    expect(SpinEngine.indexAt(list, -pi / 2 - 0.1), 1);
  });
}
