typedef DocumentCookieReader = Future<String> Function();
typedef NativeCookieReader = Future<Map<Object?, Object?>?> Function();

class LoginCredentials {
  const LoginCredentials({required this.sessdata, required this.biliJct});

  final String sessdata;
  final String biliJct;
}

class LoginCookieProbe {
  const LoginCookieProbe({
    required this.readDocumentCookies,
    required this.readNativeCookies,
  });

  final DocumentCookieReader readDocumentCookies;
  final NativeCookieReader readNativeCookies;

  Future<LoginCredentials?> read({String? documentCookies}) async {
    var visibleCookies = documentCookies ?? '';
    if (documentCookies == null) {
      try {
        visibleCookies = await readDocumentCookies();
      } catch (_) {
        visibleCookies = '';
      }
    }
    final cookies = _parseCookieHeader(visibleCookies);
    if ((cookies['SESSDATA'] ?? '').isEmpty ||
        (cookies['bili_jct'] ?? '').isEmpty) {
      try {
        final nativeCookies = await readNativeCookies();
        if (nativeCookies != null) {
          for (final entry in nativeCookies.entries) {
            final name = entry.key?.toString() ?? '';
            final value = entry.value?.toString() ?? '';
            if (name.isNotEmpty && value.isNotEmpty) {
              cookies.putIfAbsent(name, () => value);
            }
          }
        }
      } catch (_) {
        // JavaScript cookies may still be enough on platforms without a
        // readable native cookie store.
      }
    }
    final sessdata = cookies['SESSDATA'] ?? '';
    if (sessdata.isEmpty) return null;
    return LoginCredentials(
      sessdata: sessdata,
      biliJct: cookies['bili_jct'] ?? '',
    );
  }
}

Map<String, String> _parseCookieHeader(String rawCookies) {
  final cookies = <String, String>{};
  for (final part in rawCookies.split(';')) {
    final trimmed = part.trim();
    final separator = trimmed.indexOf('=');
    if (separator <= 0) continue;
    cookies[trimmed.substring(0, separator).trim()] = trimmed
        .substring(separator + 1)
        .trim();
  }
  return cookies;
}
