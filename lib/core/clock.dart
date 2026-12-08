/// Injectable time source so day/interval rules are testable.
typedef Now = DateTime Function();

/// Calendar day on the device clock, `yyyy-MM-dd` (SPEC-APP §5).
String dayKey(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}';
}
