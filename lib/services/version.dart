import 'package:package_info_plus/package_info_plus.dart';

String _version = '0.0.0';

String appVersion() => _version;

Future<void> loadAppVersion() async {
  try {
    _version = (await PackageInfo.fromPlatform()).version;
  } catch (_) {
    // keep the placeholder
  }
}

/// Compares dotted versions: 1.2.10 is newer than 1.2.9. Build suffixes are ignored.
int compareVersions(String a, String b) {
  List<int> parse(String v) => v
      .trim()
      .replaceFirst(RegExp('^v', caseSensitive: false), '')
      .split(RegExp('[-+]'))
      .first
      .split('.')
      .map((p) => int.tryParse(p) ?? 0)
      .toList();
  final x = parse(a), y = parse(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final c = (i < x.length ? x[i] : 0).compareTo(i < y.length ? y[i] : 0);
    if (c != 0) return c;
  }
  return 0;
}

enum UpdateState { ok, optional, required }

UpdateState updateState(String current, {String? latest, String? min}) {
  if (min != null && compareVersions(current, min) < 0) return UpdateState.required;
  if (latest != null && compareVersions(current, latest) < 0) return UpdateState.optional;
  return UpdateState.ok;
}
