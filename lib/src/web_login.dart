import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'bili_api.dart';
import 'login_cookie_probe.dart';
import 'login_navigation.dart';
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
  bool _passwordFormActivated = false;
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
            if (mounted) setState(() => _loading = true);
          },
          onNavigationRequest: (request) {
            switch (decideLoginNavigation(request.url)) {
              case LoginNavigationAction.navigate:
                return NavigationDecision.navigate;
              case LoginNavigationAction.completeLogin:
                unawaited(_onLoginSuccess());
                return NavigationDecision.prevent;
              case LoginNavigationAction.block:
                if (mounted) {
                  setState(() => _status = '已阻止跳转到外部应用，请继续在上方登录');
                }
                unawaited(_checkLoginStatus(force: true));
                return NavigationDecision.prevent;
            }
          },
          onPageFinished: (url) async {
            if (mounted) setState(() => _loading = false);
            await _injectLoginDetector();
            _startCookieChecks();
            final passwordFormVisible = await _ensurePasswordForm();
            await _checkLoginStatus();
            if (mounted && !_finishingLogin) {
              setState(
                () => _status = passwordFormVisible
                    ? '请在上方输入账号和密码'
                    : '请点击页面中的“账号密码登录”',
              );
            }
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
      // Native CookieManager reads run through Android's platform thread.
      // A four-second fallback is enough because successful redirects also
      // trigger an immediate check, and it avoids fighting the keyboard while
      // the user types credentials or solves a captcha.
      const Duration(seconds: 4),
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

  Future<bool> _ensurePasswordForm() async {
    if (_passwordFormActivated && await _passwordFormIsVisible()) return true;
    _passwordFormActivated = false;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      if (await _passwordFormIsVisible()) {
        _passwordFormActivated = true;
        return true;
      }
      try {
        await _controller.runJavaScript(r'''
          (function() {
            function normalizedText(node) {
              return (node.innerText || node.textContent || '')
                .replace(/\s+/g, '')
                .trim();
            }
            var nodes = Array.from(document.querySelectorAll(
              'button, a, [role="button"], span, div'
            ));
            var target = nodes.find(function(node) {
              var rect = node.getBoundingClientRect();
              var style = window.getComputedStyle(node);
              return normalizedText(node) === '账号密码登录' &&
                rect.width > 0 && rect.height > 0 &&
                style.display !== 'none' && style.visibility !== 'hidden';
            });
            if (target) {
              var clickable = target.closest(
                'button, a, [role="button"], .login-type-toggle'
              ) || target;
              clickable.dispatchEvent(new MouseEvent('click', {
                bubbles: true,
                cancelable: true,
                view: window
              }));
            }
          })();
        ''');
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }
    _passwordFormActivated = await _passwordFormIsVisible();
    return _passwordFormActivated;
  }

  Future<bool> _passwordFormIsVisible() async {
    try {
      final result = await _controller.runJavaScriptReturningResult(r'''
          Array.from(document.querySelectorAll('input[type="password"]'))
            .some(function(input) {
              var rect = input.getBoundingClientRect();
              var style = window.getComputedStyle(input);
              return rect.width > 0 && rect.height > 0 &&
                style.display !== 'none' &&
                style.visibility !== 'hidden' &&
                style.opacity !== '0';
            })
        ''');
      return result == true || result.toString() == 'true';
    } catch (_) {
      return false;
    }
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
        }, 2000);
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
        title: const Text('账号密码登录'),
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
                    if (_status!.startsWith('登录成功'))
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      const Icon(Icons.info_outline_rounded, size: 18),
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
