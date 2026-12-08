import 'dart:math';

import 'package:flutter/painting.dart';

enum SpinMode { normal, elimination, multi, teams }

SpinMode spinModeFrom(String? s) => SpinMode.values.firstWhere((m) => m.name == s, orElse: () => SpinMode.normal);

class WheelItem {
  final String id;
  final String label;
  final int color; // ARGB
  final int weight; // 1..10

  const WheelItem({required this.id, required this.label, required this.color, this.weight = 1});

  Color get colorValue => Color(color);

  WheelItem copyWith({String? label, int? color, int? weight}) =>
      WheelItem(id: id, label: label ?? this.label, color: color ?? this.color, weight: weight ?? this.weight);

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'color': color, 'weight': weight};

  factory WheelItem.fromJson(Map<String, dynamic> j) => WheelItem(
        id: j['id'] as String? ?? newId(),
        label: (j['label'] as String? ?? '').trim(),
        color: j['color'] as int? ?? 0xFF5C6BC0,
        weight: ((j['weight'] as int?) ?? 1).clamp(1, 10),
      );
}

class Wheel {
  static const int maxNameLength = 40;
  static const int maxItemLength = 40;
  static const int minItems = 2;
  static const int maxItems = 30;
  static const int minDuration = 2;
  static const int maxDuration = 10;

  final String id;
  final String name;
  final List<WheelItem> items;
  final String skinId;
  final String soundId;
  final bool soundOn;
  final int spinDurationSec;
  final bool isBuiltIn;
  final String? builtInKey;
  final bool normalOnly;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Wheel({
    required this.id,
    required this.name,
    required this.items,
    this.skinId = 'classic',
    this.soundId = 'classic',
    this.soundOn = true,
    this.spinDurationSec = 4,
    this.isBuiltIn = false,
    this.builtInKey,
    this.normalOnly = false,
    required this.createdAt,
    required this.updatedAt,
  });

  Wheel copyWith({
    String? id,
    String? name,
    List<WheelItem>? items,
    String? skinId,
    String? soundId,
    bool? soundOn,
    int? spinDurationSec,
    bool? isBuiltIn,
    String? builtInKey,
    bool? normalOnly,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) =>
      Wheel(
        id: id ?? this.id,
        name: name ?? this.name,
        items: items ?? this.items,
        skinId: skinId ?? this.skinId,
        soundId: soundId ?? this.soundId,
        soundOn: soundOn ?? this.soundOn,
        spinDurationSec: spinDurationSec ?? this.spinDurationSec,
        isBuiltIn: isBuiltIn ?? this.isBuiltIn,
        builtInKey: builtInKey ?? this.builtInKey,
        normalOnly: normalOnly ?? this.normalOnly,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((i) => i.toJson()).toList(),
        'skinId': skinId,
        'soundId': soundId,
        'soundOn': soundOn,
        'spinDurationSec': spinDurationSec,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory Wheel.fromJson(Map<String, dynamic> j) => Wheel(
        id: j['id'] as String,
        name: j['name'] as String? ?? '',
        items: ((j['items'] as List?) ?? const []).whereType<Map<String, dynamic>>().map(WheelItem.fromJson).toList(),
        skinId: j['skinId'] as String? ?? 'classic',
        soundId: j['soundId'] as String? ?? 'classic',
        soundOn: j['soundOn'] as bool? ?? true,
        spinDurationSec: ((j['spinDurationSec'] as int?) ?? 4).clamp(minDuration, maxDuration),
        createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int? ?? 0),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(j['updatedAt'] as int? ?? 0),
      );

  /// Validation used by the editor. Returns l10n keys of problems (empty = ok).
  List<String> validate() {
    final errors = <String>[];
    final n = name.trim();
    if (n.isEmpty) errors.add('editor.err_name_required');
    if (n.length > maxNameLength) errors.add('editor.err_name_long');
    final labels = items.map((i) => i.label.trim()).where((l) => l.isNotEmpty).toList();
    if (labels.length < minItems) errors.add('editor.err_min_items');
    if (labels.length > maxItems) errors.add('editor.err_max_items');
    if (items.any((i) => i.label.trim().length > maxItemLength)) errors.add('editor.err_item_long');
    return errors;
  }
}

class SpinRecord {
  final String id;
  final String wheelId;
  final String wheelName;
  final SpinMode mode;
  final List<String> results;
  final List<List<String>>? teams;
  final DateTime at;

  const SpinRecord({
    required this.id,
    required this.wheelId,
    required this.wheelName,
    required this.mode,
    required this.results,
    this.teams,
    required this.at,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'wheelId': wheelId,
        'wheelName': wheelName,
        'mode': mode.name,
        'results': results,
        if (teams != null) 'teams': teams,
        'at': at.millisecondsSinceEpoch,
      };

  factory SpinRecord.fromJson(Map<String, dynamic> j) => SpinRecord(
        id: j['id'] as String? ?? newId(),
        wheelId: j['wheelId'] as String? ?? '',
        wheelName: j['wheelName'] as String? ?? '',
        mode: spinModeFrom(j['mode'] as String?),
        results: ((j['results'] as List?) ?? const []).whereType<String>().toList(),
        teams: (j['teams'] as List?)?.map((t) => (t as List).whereType<String>().toList()).toList(),
        at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int? ?? 0),
      );
}

final Random _idRandom = Random.secure();

/// Short random id (time + 48 random bits), unique enough for local records.
String newId() {
  final r = List<int>.generate(6, (_) => _idRandom.nextInt(256));
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) + r.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
