import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLang { en, mn }

class AppLocale extends ChangeNotifier {
  static const _key = 'app_lang';

  AppLang _lang = AppLang.mn; // default Mongolian
  AppLang get lang => _lang;

  static final AppLocale instance = AppLocale._();
  AppLocale._();

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getString(_key);
    if (v == 'en') _lang = AppLang.en;
    if (v == 'mn') _lang = AppLang.mn;
  }

  Future<void> setLang(AppLang l) async {
    _lang = l;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, l.name);
  }

  String t(String en, String mn) {
    return _lang == AppLang.en ? en : mn;
  }
}
