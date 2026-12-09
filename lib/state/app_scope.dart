import 'package:material_ui/material_ui.dart';

import 'app_controller.dart';

class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.controller, required super.child});
  final AppController controller;

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.controller;

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      controller != oldWidget.controller;
}
