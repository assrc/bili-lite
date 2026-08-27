enum LoginNavigationAction { navigate, completeLogin, block }

LoginNavigationAction decideLoginNavigation(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  final scheme = uri?.scheme.toLowerCase() ?? '';
  if (scheme == 'bilibili' || scheme == 'biliblue') {
    return LoginNavigationAction.completeLogin;
  }
  if (scheme == 'intent') {
    final lowerUrl = rawUrl.toLowerCase();
    if (lowerUrl.contains('scheme=bilibili') ||
        lowerUrl.contains('scheme=biliblue') ||
        lowerUrl.contains('package=tv.danmaku.bili')) {
      return LoginNavigationAction.completeLogin;
    }
    return LoginNavigationAction.block;
  }
  if (scheme.isEmpty ||
      scheme == 'http' ||
      scheme == 'https' ||
      scheme == 'about' ||
      scheme == 'data' ||
      scheme == 'blob') {
    return LoginNavigationAction.navigate;
  }
  return LoginNavigationAction.block;
}
