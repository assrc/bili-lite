# Bili Lite Android

一个使用 Flutter 开发的轻量哔哩哔哩 Android 客户端，不部署自建后端，直接请求哔哩哔哩网页端公开接口。

> [!IMPORTANT]
> 本项目是非官方、非商业的学习项目，与哔哩哔哩及其关联公司无关。
> “哔哩哔哩”、相关名称、商标和内容权利归其各自权利人所有。

## 当前功能

- 浏览热门视频
- 热门、搜索和关注流均支持滑动到底自动追加
- 搜索公开视频（普通网页接口失败时自动使用 WBI 签名接口）
- 哔哩哔哩扫码登录或内嵌官方账号密码登录，登录后首页默认展示个人关注视频流
- 登录会话使用 Android Keystore 加密保存在本机，可随时退出并清除
- 视频详情、UP 主、播放/弹幕/收藏数据
- 自定义 Android 视频播放器，支持进度拖动、双击快退/快进 10 秒、横屏沉浸式全屏
- 全屏时按一次系统返回键恢复竖屏，播放不中断
- 视频评论区、热门评论与分页加载，支持完整楼中楼回复
- 全部评论独立页，上滑自动加载后续评论
- 实时弹幕覆盖播放，支持开关、透明度、字号、速度、显示区域和类型过滤
- 弹幕偏好持久保存在本机
- 根据当前账号与视频能力切换 1080P、720P 等播放画质
- 播放设置支持自动、硬件、软件解码，以及 H.264、H.265/HEVC、AV1 编码选择和倍速播放
- 首播优先：封面直接过渡到视频，相关推荐、评论和弹幕异步加载，不阻塞首帧
- 使用哔哩哔哩国内接口返回的 CDN 主线路，并在连接失败时自动尝试备用线路
- 播放画质、编码、解码和倍速偏好持久保存在本机
- 多 P 选集
- 相关推荐

## 运行

```bash
flutter pub get
flutter run
```

测试和构建：

```bash
flutter analyze
flutter test
flutter test integration_test/personal_feed_test.dart -d emulator-5554
flutter build apk --debug
flutter build apk --release --split-per-abi
```

## 正式签名

Release 构建不再使用 Android 调试密钥。可以复制
`android/key.properties.example` 为 `android/key.properties` 并填写本机密钥，
或者设置以下环境变量：

```bash
BILI_RELEASE_STORE_FILE=/absolute/path/to/release.jks
BILI_RELEASE_STORE_PASSWORD=...
BILI_RELEASE_KEY_ALIAS=...
BILI_RELEASE_KEY_PASSWORD=...
flutter build apk --release --split-per-abi
```

`key.properties`、JKS 和 keystore 文件均已被 Git 忽略，不应提交。

## 隐私与安全

- 项目不使用自建后端，不收集或上传用户 Cookie。
- 账号和密码由哔哩哔哩官方页面处理，Bili Lite 不读取、记录或保存明文密码。
- 登录会话仅保存在 Android 系统安全存储中。
- 请勿在 Issue、日志或 Pull Request 中粘贴真实 Cookie、`SESSDATA`、Token、设备标识或本机路径。
- 安全问题请按照 [SECURITY.md](SECURITY.md) 私下报告。

## 参与贡献

提交代码前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md)，并确保通过：

```bash
flutter analyze
flutter test
```

## 边界

- 不启动、不依赖自建 HTTP 后端。
- 登录只打开哔哩哔哩官方验证页；Cookie 不会发送给第三方服务器。
- 播放地址会过期，每次打开视频或切换分集时重新获取。
- 当前仅支持无需登录即可访问的公开视频，不绕过登录、会员、付费、地区限制或 DRM。
- 这是非官方个人项目，使用与分发时应遵守哔哩哔哩服务条款和内容版权要求。

## License

代码基于 [MIT License](LICENSE) 开源。第三方名称、商标、视频、封面及其他内容不在该许可证授权范围内。
