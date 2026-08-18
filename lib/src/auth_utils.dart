const loginCookieNames = {
  'SESSDATA',
  'bili_jct',
  'DedeUserID',
  'DedeUserID__ckMd5',
  'sid',
  'buvid3',
  'buvid4',
  'b_nut',
  'CURRENT_FNVAL',
};

Map<String, String> extractLoginCookies(
  String setCookieHeader,
  String? redirectUrl,
) {
  final cookies = <String, String>{};
  final matches = RegExp(
    r'(?:^|,\s*)([A-Za-z][A-Za-z0-9_]*)=([^;,]*)',
  ).allMatches(setCookieHeader);
  for (final match in matches) {
    final name = match.group(1)!;
    if (loginCookieNames.contains(name)) cookies[name] = match.group(2)!;
  }

  final uri = Uri.tryParse(redirectUrl ?? '');
  if (uri != null) {
    for (final part in uri.query.split('&')) {
      final separator = part.indexOf('=');
      if (separator <= 0) continue;
      final name = Uri.decodeQueryComponent(part.substring(0, separator));
      if (loginCookieNames.contains(name) && !cookies.containsKey(name)) {
        cookies[name] = part.substring(separator + 1);
      }
    }
  }
  return cookies;
}
