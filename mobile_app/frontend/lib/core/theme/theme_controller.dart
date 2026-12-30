import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vehnway/core/constants/app_gradients.dart';

/// Light / dark switch, saved on the device.
class ThemeController {
  ThemeController._();

  static const _key = 'light_mode';
  static final ValueNotifier<bool> light = ValueNotifier(false);

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _apply(prefs.getBool(_key) ?? false);
  }

  static Future<void> setLight(bool value) async {
    _apply(value);
    // Colour tokens are read during build, so rebuild every element.
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(rebuild);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }

  static void _apply(bool value) {
    AppColors.isLight = value;
    light.value = value;
    SystemChrome.setSystemUIOverlayStyle(
      value ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
    );
  }
}
