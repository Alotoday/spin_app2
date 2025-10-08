import 'package:flutter/foundation.dart';
import 'package:lucky_round/services/shared_preferences/user_storage.dart';

class UserPointRepository {
  UserPointRepository._privateConsrtructor();

  static final UserPointRepository _instance =
      UserPointRepository._privateConsrtructor();
  static UserPointRepository get instance => _instance;

  final ValueNotifier<int> _pointNotifier = ValueNotifier<int>(
    UserStorage.instance.getUserPoint(),
  );

  ValueNotifier<int> get pointNotifier => _pointNotifier;

  void refreshPoint() {
    final current = UserStorage.instance.getUserPoint();
    _pointNotifier.value = current;
  }

  Future<void> addPoint(int delta) async {
    final current = UserStorage.instance.getUserPoint();
    final updated = current + delta;
    await UserStorage.instance.updateUserPoint(updated);
    _pointNotifier.value = updated;
  }

  Future<void> subtractPoint(int delta) async {
    final current = UserStorage.instance.getUserPoint();
    final updated = (current - delta >= 0) ? current - delta : 0;
    await UserStorage.instance.updateUserPoint(updated);
    _pointNotifier.value = updated;
  }
}
