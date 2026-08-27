import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'bili_api.dart';
import 'login_cookie_probe.dart';
import 'models.dart';

/// Full-screen WebView that loads Bilibili's official login page.
/// Handles all captcha types (click-text, slider, etc.) automatically.
/// Returns [BiliUser] on successful login, or null if cancelled.
class WebLoginScreen extends StatefulWidget {
  const WebLoginScreen({super.key, required this.service});

  final BiliService service;

  static Future<BiliUser?> show(
    BuildContext context, {
    required BiliService service,
  }) {
    return Navigator.of(context).push<BiliUser?>(
      MaterialPageRoute(
        builder: (_) => WebLoginScreen(service: service),
        fullscreenDialog: true,
      ),
    );
  }

  /// Clears the embedded browser session when the app account logs out.
  static Future<void> clearCookies() => WebViewCookieManager().clearCookies();

  @override
  State<WebLoginScreen> createState() => _WebLoginScreenState();
}

class _WebLoginScreenState extends State<WebLoginScreen> {
  late final WebViewController _controller;
  late final LoginCookieProbe _cookieProbe;
  Timer? _cookieCheckTimer;
  bool _loading = true;
  String? _status;
  bool _checkingLogin = false;
  bool _finishingLogin = false;
  String? _lastAttemptedSessdata;
  DateTime? _lastAttemptAt;

  static const _platform = MethodChannel('com.bililite/cookies');

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'LoginBridge',
        onMessageReceived: (message) {
          final text = message.message;
          if (text.startsWith('LOGGED_IN:')) {
            _extractCookiesAndFinish(text.substring(10));
          }
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            setState(() => _loading = true);
          },
          onNavigationRequest: (request) {
            // Bilibili redirects to bilibili:// after successful login.
            if (request.url.startsWith('bilibili://')) {
              _onLoginSuccess();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
          onPageFinished: (url) async {
            if (mounted) setState(() => _loading = false);
            await _injectLoginDetector();
            _startCookieChecks();
            await _checkLoginStatus(showWaitingStatus: true);
          },
        ),
      )
      ..loadRequest(Uri.parse('https://passport.bilibili.com/login'));
    _cookieProbe = LoginCookieProbe(
      readDocumentCookies: _readDocumentCookies,
      readNativeCookies: _readNativeCookies,
    );
  }

  @override
  void dispose() {
    _cookieCheckTimer?.cancel();
    super.dispose();
  }

  void _startCookieChecks() {
    _cookieCheckTimer ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_checkLoginStatus()),
    );
  }

  Future<String> _readDocumentCookies() async {
    final result = await _controller.runJavaScriptReturningResult(
      r'document.cookie',
    );
    if (result is String) return result;
    final text = result.toString();
    if (text.length >= 2 && text.startsWith('"') && text.endsWith('"')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is String) return decoded;
      } catch (_) {}
    }
    return text;
  }

  Future<Map<Object?, Object?>?> _readNativeCookies() async {
    if (kIsWeb) return null;
    final merged = <Object?, Object?>{};
    for (final url in const [
      'https://passport.bilibili.com',
      'https://www.bilibili.com',
    ]) {
      try {
        final cookies = await _platform.invokeMethod<Map<Object?, Object?>>(
          'getCookies',
          {'url': url},
        );
        if (cookies != null) merged.addAll(cookies);
      } catch (_) {}
    }
    return merged;
  }

  Future<void> _injectLoginDetector() async {
    await _controller.runJavaScript(r'''
      (function() {
        if (window.__loginCheckInjected) return;
        window.__loginCheckInjected = true;
        window.__loginCheckInterval = setInterval(function() {
          var cookies = document.cookie || '';
          if (cookies.indexOf('SESSDATA=') !== -1) {
            clearInterval(window.__loginCheckInterval);
            LoginBridge.postMessage('LOGGED_IN:' + cookies);
          }
        }, 1000);
      })();
    ''');
  }

  Future<void> _checkLoginStatus({
    String? documentCookies,
    bool showWaitingStatus = false,
    bool force = false,
  }) async {
    if (!mounted || _checkingLogin || _finishingLogin) return;
    _checkingLogin = true;
    try {
      final credentials = await _cookieProbe.read(
        documentCookies: documentCookies,
      );
      if (credentials == null) {
        if (showWaitingStatus && mounted) {
          setState(() => _status = '请在上方完成登录');
        }
        return;
      }

      final now = DateTime.now();
      final repeatedTooSoon =
          !force &&
          _lastAttemptedSessdata == credentials.sessdata &&
          _lastAttemptAt != null &&
          now.difference(_lastAttemptAt!) < const Duration(seconds: 5);
      if (repeatedTooSoon) return;
      _lastAttemptedSessdata = credentials.sessdata;
      _lastAttemptAt = now;
      await _finishLogin(credentials);
    } catch (_) {
      if (showWaitingStatus && mounted) {
        setState(() => _status = '请在上方完成登录');
      }
    } finally {
      _checkingLogin = false;
    }
  }

  /// Called when Bilibili redirects to bilibili:// after login success.
  Future<void> _onLoginSuccess() async {
    await _checkLoginStatus(force: true, showWaitingStatus: true);
  }

  Future<void> _extractCookiesAndFinish(String rawCookies) async {
    await _checkLoginStatus(documentCookies: rawCookies, force: true);
  }

  Future<void> _finishLogin(LoginCredentials credentials) async {
    if (!mounted || _finishingLogin) return;
    _finishingLogin = true;
    setState(() => _status = '登录成功，正在验证账号…');
    try {
      final user = await widget.service.loginWithCookie(
        credentials.sessdata,
        credentials.biliJct,
      );
      _cookieCheckTimer?.cancel();
      if (mounted) Navigator.of(context).pop(user);
    } catch (error) {
      if (mounted) {
        setState(() => _status = '登录验证失败：$error');
      }
    } finally {
      _finishingLogin = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('B站登录'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('取消'),
          ),
        ],
      ),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading)
            Container(
              color: Colors.white,
              child: const Center(child: CircularProgressIndicator()),
            ),
          if (_status != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Theme.of(context).colorScheme.primaryContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_status!)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
