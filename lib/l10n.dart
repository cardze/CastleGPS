import 'dart:ui';

/// Picks the text for the phone's language: Chinese or English.
String tr(String en, String zh) =>
    PlatformDispatcher.instance.locale.languageCode == 'zh' ? zh : en;
