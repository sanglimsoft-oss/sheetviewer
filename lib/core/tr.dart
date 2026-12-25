import 'package:flutter/widgets.dart';

/// Returns [ko] on Korean devices and [en] elsewhere.
String tr(BuildContext context, String en, String ko) =>
    Localizations.localeOf(context).languageCode == 'ko' ? ko : en;
