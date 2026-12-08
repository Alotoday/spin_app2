import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/widgets.dart';

/// Current app language code ('en'/'vi'); 'en' when EasyLocalization is absent
/// (e.g. in widget tests).
String currentLang(BuildContext context) =>
    EasyLocalization.of(context)?.currentLocale?.languageCode ?? 'en';
