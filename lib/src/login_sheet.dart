import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bili_api.dart';
import 'models.dart';
import 'web_login.dart';

class LoginSheet extends StatefulWidget {
  const LoginSheet({super.key, required this.service});

  final BiliService service;

  @override
  State<LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<LoginSheet> {
  LoginQr? _qr;
  Timer? _timer;
  bool _loading = true;
  bool _polling = false;
  String _status = '正在生成安全登录二维码…';
  String? _error;

  // Login mode toggle
  bool _showPassword = false;

  @override
  void initState() {
    super.initState();
    _createQr();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _createQr() async {
    _timer?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _status = '正在生成安全登录二维码…';
    });
    try {
      final qr = await widget.service.createLoginQr();
      if (!mounted) return;
      setState(() {
        _qr = qr;
        _loading = false;
        _status = '使用哔哩哔哩 App 扫码并确认';
      });
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
      unawaited(_poll());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _poll() async {
    final qr = _qr;
    if (qr == null || _polling) return;
    _polling = true;
    try {
      final result = await widget.service.pollLogin(qr.key);
      if (!mounted) return;
      setState(() {
        _error = null;
        _status = result.message;
      });
      if (result.status == LoginQrStatus.expired) {
        _timer?.cancel();
      } else if (result.status == LoginQrStatus.success &&
          result.user != null) {
        _timer?.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (mounted) Navigator.of(context).pop(result.user);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _polling = false;
    }
  }

  Future<void> _openOfficialLogin() async {
    final url = _qr?.url;
    if (url == null) return;
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      setState(() => _error = '无法打开浏览器，请直接扫描二维码');
    }
  }

  Future<void> _passwordLogin() async {
    final user = await WebLoginScreen.show(context, service: widget.service);
    if (!mounted) return;
    if (user != null) {
      _timer?.cancel();
      Navigator.of(context).pop(user);
    }
  }

  Widget _buildPasswordForm(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 24),
        Icon(
          Icons.login_rounded,
          size: 48,
          color: isDark ? Colors.white70 : Colors.black54,
        ),
        const SizedBox(height: 16),
        Text(
          '使用B站账号登录',
          style: TextStyle(
            fontSize: 15,
            color: isDark ? Colors.white70 : Colors.black54,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '在官方页面完成手机号、验证码或账号密码登录',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? const Color(0xFF929CAC) : const Color(0xFF8E8E93),
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _passwordLogin,
            child: const Text('打开登录页面'),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dragHandleColor = isDark
        ? const Color(0x44FFFFFF)
        : const Color(0x33000000);
    final subtitleColor = isDark
        ? const Color(0xFF929CAC)
        : const Color(0xFF8E8E93);
    final statusColor = isDark
        ? const Color(0xFFB7BFCA)
        : const Color(0xFF8E8E93);
    final errorColor = const Color(0xFFFF8BA3);
    final footerColor = isDark
        ? const Color(0xFF697383)
        : const Color(0xFF8E8E93);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: dragHandleColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                '登录哔哩哔哩',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 7),
              Text(
                '登录后首页自动切换为你的关注视频流',
                style: TextStyle(color: subtitleColor, fontSize: 13),
              ),
              const SizedBox(height: 16),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment<bool>(
                    value: false,
                    label: Text('扫码登录'),
                    icon: Icon(Icons.qr_code_2_rounded),
                  ),
                  ButtonSegment<bool>(
                    value: true,
                    label: Text('网页登录'),
                    icon: Icon(Icons.lock_outline_rounded),
                  ),
                ],
                selected: {_showPassword},
                onSelectionChanged: (selected) {
                  setState(() {
                    _showPassword = selected.first;
                    if (!_showPassword) {
                      _timer?.cancel();
                      _createQr();
                    } else {
                      _timer?.cancel();
                    }
                  });
                },
              ),
              const SizedBox(height: 20),
              if (_showPassword)
                _buildPasswordForm(context)
              else ...[
                SizedBox(
                  width: 224,
                  height: 224,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: _loading
                          ? const Center(child: CircularProgressIndicator())
                          : _qr == null
                          ? const Icon(
                              Icons.qr_code_2_rounded,
                              size: 110,
                              color: Color(0xFFBEC4CD),
                            )
                          : QrImageView(
                              data: _qr!.url,
                              version: QrVersions.auto,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Colors.black,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Colors.black,
                              ),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _error ?? _status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _error == null ? statusColor : errorColor,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _qr == null ? null : _openOfficialLogin,
                        icon: const Icon(Icons.open_in_browser_rounded),
                        label: const Text('浏览器验证'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: _loading ? null : _createQr,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('刷新二维码'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text(
                '会话仅加密保存在本机 Android Keystore，不会上传到其他服务器。',
                textAlign: TextAlign.center,
                style: TextStyle(color: footerColor, fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
