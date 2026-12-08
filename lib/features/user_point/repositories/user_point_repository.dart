import 'package:flutter/foundation.dart';
import 'package:lucky_round/app_services.dart';

/// Legacy facade over [EconomyStore] for the old screens (removed in phase 3).
class UserPointRepository {
  UserPointRepository._();
  static final UserPointRepository instance = UserPointRepository._();

  ValueNotifier<int> get pointNotifier => AppServices.I.economy.points;

  void refreshPoint() {}

  Future<void> addPoint(int delta) => AppServices.I.economy.addPoints(delta);

  Future<void> subtractPoint(int delta) => AppServices.I.economy.setPoints(AppServices.I.economy.points.value - delta);
}
