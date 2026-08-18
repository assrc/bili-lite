# Security Policy

## Supported version

安全修复只针对 `main` 分支的最新版本。

## Reporting a vulnerability

请通过 GitHub 仓库的 **Security > Report a vulnerability** 私下提交报告，
不要在公开 Issue 中发布漏洞细节、Cookie、访问令牌、真实账号信息或用户数据。

报告中可以包含复现步骤、受影响版本和经过脱敏的日志。请确保所有会话信息、
设备标识和本机路径均已删除或替换。

## Credential handling

应用只在设备本机保存登录会话，并使用系统安全存储。项目不需要自建服务端密钥。
Release 签名文件和密码必须保存在仓库之外；仓库仅提供无真实凭据的配置示例。
