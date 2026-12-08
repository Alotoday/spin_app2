import 'dart:math';

import 'package:lucky_round/data/models.dart';

/// Pure spin logic (SPEC-APP §3.4.1). Random is injectable for tests.
class SpinEngine {
  final Random random;
  SpinEngine([Random? random]) : random = random ?? Random();

  /// Weighted pick of one index among [items].
  int pickIndex(List<WheelItem> items) {
    assert(items.isNotEmpty);
    final total = items.fold<int>(0, (s, i) => s + i.weight);
    var r = random.nextInt(total);
    for (var i = 0; i < items.length; i++) {
      r -= items[i].weight;
      if (r < 0) return i;
    }
    return items.length - 1;
  }

  /// [count] distinct items, weighted, in pick order.
  List<WheelItem> pickMany(List<WheelItem> items, int count) {
    final pool = [...items];
    final out = <WheelItem>[];
    final n = count.clamp(1, items.length);
    while (out.length < n) {
      out.add(pool.removeAt(pickIndex(pool)));
    }
    return out;
  }

  /// Random, even split into [teamCount] teams (weights ignored). Team sizes
  /// differ by at most one.
  List<List<WheelItem>> teams(List<WheelItem> items, int teamCount) {
    final n = teamCount.clamp(2, items.length < 2 ? 2 : items.length);
    final shuffled = [...items]..shuffle(random);
    final out = List.generate(n, (_) => <WheelItem>[]);
    for (var i = 0; i < shuffled.length; i++) {
      out[i % n].add(shuffled[i]);
    }
    return out;
  }

  /// Rotation (radians, clockwise) that brings a random point inside segment
  /// [index] under the top pointer, after [extraTurns] full turns, starting from
  /// [currentAngle]. Segments are drawn clockwise from the top, sized by weight.
  double targetAngle({required List<WheelItem> items, required int index, required double currentAngle, int extraTurns = 5}) {
    final total = items.fold<int>(0, (s, i) => s + i.weight);
    var start = 0.0;
    for (var i = 0; i < index; i++) {
      start += items[i].weight / total;
    }
    final size = items[index].weight / total;
    // Land somewhere in the middle 70% of the segment, never on a border.
    final within = start + size * (0.15 + 0.7 * random.nextDouble());
    final landing = 2 * pi * within; // segment position measured clockwise from top
    // The wheel rotates clockwise by `a`; the item under the pointer is at
    // position (-a mod 2π). We need -a ≡ landing → a ≡ 2π - landing.
    final base = currentAngle - currentAngle % (2 * pi);
    var target = base + 2 * pi * extraTurns + (2 * pi - landing);
    if (target - currentAngle < 2 * pi * 2) target += 2 * pi * 2;
    return target;
  }

  /// Index of the segment under the top pointer for a wheel rotated by [angle].
  static int indexAt(List<WheelItem> items, double angle) {
    final total = items.fold<int>(0, (s, i) => s + i.weight);
    var pos = (-angle) % (2 * pi);
    if (pos < 0) pos += 2 * pi;
    final frac = pos / (2 * pi);
    var acc = 0.0;
    for (var i = 0; i < items.length; i++) {
      acc += items[i].weight / total;
      if (frac < acc) return i;
    }
    return items.length - 1;
  }
}
