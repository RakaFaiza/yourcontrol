import 'package:flutter/foundation.dart';

class AppDataRefreshNotifier extends ChangeNotifier {
  AppDataRefreshNotifier._();

  static final AppDataRefreshNotifier instance = AppDataRefreshNotifier._();

  void notifyDataChanged() => notifyListeners();
}
