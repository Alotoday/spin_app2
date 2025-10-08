import 'dart:ui';

class SpinWheelItemDTO {
  String name; //max 30 characters
  Color color;
  int count;
  int percent;

  SpinWheelItemDTO({
    required this.name,
    required this.color,
    required this.count,
    required this.percent,
  });

  SpinWheelItemDTO copyWith({
    String? name,
    Color? color,
    int? count,
    int? percent,
  }) {
    return SpinWheelItemDTO(
      name: name ?? this.name,
      color: color ?? this.color,
      count: count ?? this.count,
      percent: percent ?? this.percent,
    );
  }
}
