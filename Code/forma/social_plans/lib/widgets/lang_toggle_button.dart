import 'package:flutter/material.dart';
import '../core/app_locale.dart';

class LangToggleButton extends StatelessWidget {
  final Color? color;
  const LangToggleButton({super.key, this.color});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: AppLocale.instance.lang == AppLang.en ? 'Switch language' : 'Хэл солих',
      icon: const Icon(Icons.language),
      color: color,
      onPressed: () {
        final current = AppLocale.instance.lang;
        AppLocale.instance.setLang(current == AppLang.en ? AppLang.mn : AppLang.en);
      },
    );
  }
}
