// Single entry point for Flutter's Material and Cupertino libraries.
//
// Flutter 3.47+ deprecates `package:flutter/material.dart` and
// `package:flutter/cupertino.dart` in favour of the `material_ui` and
// `cupertino_ui` packages. `adaptive_platform_ui` (1.0.2) still builds on the
// SDK libraries, and its themes/widgets are not type-compatible with the new
// packages, so this app uses the SDK libraries everywhere. Importing them only
// through this file keeps the deprecation in one place and makes a later
// migration a one-file change.
// ignore_for_file: deprecated_member_use
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

export 'package:flutter/cupertino.dart' hide RefreshCallback;
export 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform, ValueListenable;
export 'package:flutter/material.dart';

// Localizations delegates for Material + Cupertino widgets. Defined here
// because the SDK localization classes are deprecated as well.
const sdkLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
];
