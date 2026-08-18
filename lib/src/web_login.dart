import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'bili_api.dart';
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
  bool _loading = true;
  String? _status;
  bool _checkingLogin = false;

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
            if (!_checkingLogin) {
              _checkLoginStatus();
            }
          },
        ),
      )
      ..loadRequest(Uri.parse('https://passport.bilibili.com/login'));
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

  Future<void> _checkLoginStatus() async {
    _checkingLogin = true;
    await Future.delayed(const Duration(seconds: 2));

    try {
      final result = await _controller.runJavaScriptReturningResult(
        r'document.cookie',
      );
      final cookies = result.toString().replaceAll('"', '');
      if (cookies.contains('SESSDATA') && mounted) {
        _extractCookiesAndFinish(cookies);
      } else if (mounted) {
        setState(() => _status = '请在上方完成登录');
      }
    } catch (_) {}
    _checkingLogin = false;
  }

  /// Called when Bilibili redirects to bilibili:// after login success.
  Future<void> _onLoginSuccess() async {
    if (!mounted) return;
    setState(() => _status = '登录成功，正在获取信息…');

    try {
      String sessdata = '';
      String biliJct = '';

      // Try JS first (works for non-httpOnly cookies).
      try {
        final result = await _controller.runJavaScriptReturningResult(
          r'document.cookie',
        );
        final cookies = result.toString().replaceAll('"', '');
        for (final part in cookies.split(';')) {
          final trimmed = part.trim();
          if (trimmed.startsWith('SESSDATA=')) {
            sessdata = trimmed.substring(9);
          } else if (trimmed.startsWith('bili_jct=')) {
            biliJct = trimmed.substring(9);
          }
        }
      } catch (_) {}

      // If JS didn't get SESSDATA (likely httpOnly), use native method.
      if (sessdata.isEmpty && !kIsWeb) {
        try {
          final cookies = await _platform.invokeMethod<Map>('getCookies', {
            'url': 'https://passport.bilibili.com',
          });
          if (cookies != null) {
            sessdata = cookies['SESSDATA']?.toString() ?? '';
            biliJct = cookies['bili_jct']?.toString() ?? '';
          }
        } catch (_) {}
      }

      if (sessdata.isNotEmpty && mounted) {
        final user = await widget.service.loginWithCookie(sessdata, biliJct);
        if (mounted) Navigator.of(context).pop(user);
      } else if (mounted) {
        setState(() => _status = '无法获取登录凭证，请使用扫码登录');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _status = '登录处理失败: $e');
      }
    }
  }

  Future<void> _extractCookiesAndFinish(String rawCookies) async {
    if (!mounted) return;
    setState(() => _status = '正在获取登录信息…');

    try {
      final cookieMap = <String, String>{};
      for (final part in rawCookies.split(';')) {
        final trimmed = part.trim();
        final eq = trimmed.indexOf('=');
        if (eq > 0) {
          cookieMap[trimmed.substring(0, eq).trim()] = trimmed
              .substring(eq + 1)
              .trim();
        }
      }

      var sessdata = cookieMap['SESSDATA'] ?? '';
      var biliJct = cookieMap['bili_jct'] ?? '';

      // Try native for httpOnly cookies if JS didn't get them.
      if (sessdata.isEmpty && !kIsWeb) {
        try {
          final cookies = await _platform.invokeMethod<Map>('getCookies', {
            'url': 'https://passport.bilibili.com',
          });
          if (cookies != null) {
            sessdata = cookies['SESSDATA']?.toString() ?? '';
            biliJct = cookies['bili_jct']?.toString() ?? '';
          }
        } catch (_) {}
      }

      if (sessdata.isEmpty && mounted) {
        setState(() => _status = '登录信息不完整，请重试');
        return;
      }

      final user = await widget.service.loginWithCookie(sessdata, biliJct);

      if (mounted) {
        Navigator.of(context).pop(user);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _status = '获取用户信息失败: $e');
      }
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
