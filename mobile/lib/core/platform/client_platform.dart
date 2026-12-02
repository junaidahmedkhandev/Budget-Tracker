import 'package:flutter/foundation.dart';

/// The `X-Platform` and `/v1/config` platform name (PLAN §10.1). Platform
/// checks live only in core/platform (PLAN §3.4, ADR-0001).
String get clientPlatformName =>
    defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
