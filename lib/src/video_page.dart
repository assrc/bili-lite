import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'bili_api.dart';
import 'comments_page.dart';
import 'comments_section.dart';
import 'dash_manifest.dart';
import 'danmaku_overlay.dart';
import 'models.dart';
import 'player_seek_gesture_layer.dart';
import 'playback_settings.dart';
import 'settings.dart';
import 'space_page.dart';
import 'sponsor_block.dart';
import 'tab_swipe_physics.dart';
import 'video_card.dart';

typedef _PreparedPlayback = ({PlaySource source, VideoPlayerController player});

class VideoPage extends StatefulWidget {
  const VideoPage({super.key, required this.service, required this.summary});

  final BiliService service;
  final VideoSummary summary;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;
  late final PageController _tabPageController;
  int _tabPageIndex = 0;
  VideoDetail? _detail;
  List<VideoSummary> _related = const [];
  VideoPlayerController? _player;
  int _selectedPart = 0;
  bool _loading = true;
  String? _error;
  int _quality = 0;
  List<VideoQuality> _availableQualities = const [];
  VideoCodecPreference _activeCodec = VideoCodecPreference.auto;
  List<VideoCodecPreference> _availableCodecs = const [];
  PlaySource? _currentSource;
  PlaybackSettings _playbackSettings = const PlaybackSettings();
  final PlaybackSettingsStore _playbackSettingsStore = PlaybackSettingsStore();
  bool _hasFirstFrame = false;
  bool _switchingPlayback = false;
  int _loadGeneration = 0;
  int _frameGeneration = 0;
  final Stopwatch _routeStopwatch = Stopwatch()..start();
  bool _isFullscreen = false;
  List<DanmakuItem> _danmaku = const [];
  String? _danmakuError;
  DanmakuSettings _danmakuSettings = const DanmakuSettings();
  final DanmakuSettingsStore _danmakuSettingsStore = DanmakuSettingsStore();
  Timer? _danmakuSaveTimer;
  List<VideoComment> _comments = const [];
  bool _commentsLoading = false;
  String? _commentsError;
  int _commentNext = 0;
  int _commentTotal = 0;
  bool _commentsHasMore = true;
  final _sponsorBlock = SponsorBlockService();
  List<SponsorSegment> _sponsorSegments = const [];
  final Set<String> _skippedSegmentUuids = {};
  bool _isMuted = false;
  double _preMuteVolume = 1.0;
  SponsorSegment? _manualSkipSegment;
  bool _showSkipNotice = false;
  String _skipNoticeCategory = '';
  String _skipNoticeAction = '';
  double _skipNoticeSegmentStart = 0;
  Timer? _skipNoticeTimer;
  bool _resumeAfterLifecyclePause = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 2, vsync: this);
    _tabPageController = PageController();
    _loadDanmakuSettings();
    _initializePlayback();
  }

  Future<void> _initializePlayback() async {
    final saved = await _playbackSettingsStore.load();
    // Media3 selects the safest available decoder and automatically falls
    // back. Old libmpv-only overrides must not leak into this player.
    final settings = saved.copyWith(decodeMode: VideoDecodeMode.auto);
    if (saved.decodeMode != VideoDecodeMode.auto) {
      unawaited(_playbackSettingsStore.save(settings));
    }
    if (!mounted) return;
    setState(() => _playbackSettings = settings);
    await _loadDetail();
  }

  Future<void> _loadDanmakuSettings() async {
    final settings = await _danmakuSettingsStore.load();
    if (mounted) setState(() => _danmakuSettings = settings);
  }

  void _updateDanmakuSettings(DanmakuSettings settings) {
    setState(() => _danmakuSettings = settings);
    _danmakuSaveTimer?.cancel();
    _danmakuSaveTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        await _danmakuSettingsStore.save(settings);
      } catch (error) {
        debugPrint('Unable to persist danmaku settings: $error');
      }
    });
  }

  Future<void> _openDanmakuSettings() => showDanmakuSettingsSheet(
    context: context,
    initial: _danmakuSettings,
    itemCount: _danmaku.length,
    onChanged: _updateDanmakuSettings,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _player?.removeListener(_checkSponsorSegments);
    _skipNoticeTimer?.cancel();
    _danmakuSaveTimer?.cancel();
    _sponsorBlock.close();
    _tabController.dispose();
    _tabPageController.dispose();
    final player = _player;
    if (player != null) player.dispose();
    unawaited(
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    if (state == AppLifecycleState.resumed) {
      if (_resumeAfterLifecyclePause) {
        _resumeAfterLifecyclePause = false;
        unawaited(player.play());
      }
      return;
    }
    if (player.value.isPlaying) {
      _resumeAfterLifecyclePause = true;
      unawaited(player.pause());
    }
  }

  Future<void> _openOwnerSpace({
    required int mid,
    required String name,
    required String face,
  }) async {
    final player = _player;
    final wasPlaying = player?.value.isPlaying ?? false;
    if (wasPlaying) await player?.pause();
    if (!mounted) return;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SpacePage(
            service: widget.service,
            mid: mid,
            initialUser: SpaceUser(
              mid: mid,
              name: name,
              face: face,
              sign: '',
              sex: '',
              level: 0,
            ),
          ),
        ),
      );
    } finally {
      if (mounted &&
          wasPlaying &&
          identical(player, _player) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        await player?.play();
      }
    }
  }

  static const _playbackHeaders = <String, String>{
    'Referer': 'https://www.bilibili.com/',
    'User-Agent': 'Mozilla/5.0',
  };

  Future<VideoPlayerController> _preparePlayer(PlaySource source) async {
    final player = source.isDash
        ? VideoPlayerController.networkUrl(
            dashManifestDataUri(source),
            formatHint: VideoFormat.dash,
            httpHeaders: _playbackHeaders,
          )
        : VideoPlayerController.networkUrl(
            Uri.parse(source.url),
            httpHeaders: _playbackHeaders,
          );
    try {
      await player.initialize().timeout(const Duration(seconds: 12));
      await player.setPlaybackSpeed(_playbackSettings.speed);
      return player;
    } catch (_) {
      await player.dispose();
      rethrow;
    }
  }

  void _watchFirstFrame(
    VideoPlayerController controller,
    int frameGeneration,
    Stopwatch stopwatch,
  ) {
    unawaited(() async {
      for (var attempt = 0; attempt < 100; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        if (!mounted || frameGeneration != _frameGeneration) return;
        // Stop polling if the controller has been disposed.
        try {
          if (controller.value.position > Duration.zero ||
              controller.value.isCompleted) {
            // Media3 can advance the playback clock slightly before Android's
            // texture has presented its first frame. Keep the poster over that
            // short gap so users never see a black flash.
            await Future<void>.delayed(const Duration(milliseconds: 450));
            if (!mounted || frameGeneration != _frameGeneration) return;
            if (controller.value.position <= Duration.zero &&
                !controller.value.isCompleted) {
              continue;
            }
            debugPrint(
              'Bili Lite first frame: ${stopwatch.elapsedMilliseconds} ms',
            );
            setState(() => _hasFirstFrame = true);
            return;
          }
        } on Object {
          // Controller disposed or in an invalid state; stop polling.
          return;
        }
      }
    }());
  }

  Future<void> _setFullscreen(bool fullscreen) async {
    if (_isFullscreen == fullscreen) return;
    setState(() => _isFullscreen = fullscreen);

    if (fullscreen) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    Future<_PreparedPlayback>? fastPlayback;
    final fastCid = widget.summary.cid;
    if (fastCid > 0) fastPlayback = _prepareCid(fastCid);
    try {
      // The detail request is the only prerequisite for playback. Related
      // videos, comments and danmaku must never delay the first frame.
      final detail = await widget.service.detail(widget.summary.bvid);
      if (!mounted) return;
      setState(() => _detail = detail);
      if (detail.parts.isEmpty) throw const BiliApiException('视频没有可播放分集');
      unawaited(_loadRelated());
      unawaited(_fetchSponsorSegments());
      unawaited(_loadComments(refresh: true));
      if (fastPlayback != null && detail.parts.first.cid == fastCid) {
        await _loadPart(0, prepared: fastPlayback);
      } else {
        if (fastPlayback != null) {
          unawaited(
            fastPlayback
                .then((value) => value.player.dispose())
                .catchError((_) {}),
          );
        }
        await _loadPart(0);
      }
    } catch (error) {
      if (fastPlayback != null) {
        unawaited(
          fastPlayback
              .then((value) => value.player.dispose())
              .catchError((_) {}),
        );
      }
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<_PreparedPlayback> _prepareCid(int cid) async {
    final source = await widget.service.play(
      widget.summary.bvid,
      cid,
      quality: _playbackSettings.effectivePreferredQuality,
      codec: _playbackSettings.codec,
    );
    final player = await _preparePlayer(source);
    return (source: source, player: player);
  }

  Future<void> _loadRelated() async {
    try {
      final related = await widget.service.related(widget.summary.bvid);
      if (mounted) setState(() => _related = related);
    } catch (_) {
      // Recommendations are optional and must not affect playback.
    }
  }

  Future<void> _fetchSponsorSegments() async {
    try {
      final segments = await _sponsorBlock.fetchSegments(widget.summary.bvid);
      if (!mounted) return;
      setState(() {
        _sponsorSegments = segments;
        _skippedSegmentUuids.clear();
      });
    } catch (_) {
      // Non-critical — silently fail.
    }
  }

  void _checkSponsorSegments() {
    final player = _player;
    if (player == null || !player.value.isInitialized) return;
    if (player.value.hasError) {
      if (_error == null && mounted) {
        setState(
          () => _error = '视频播放失败：${player.value.errorDescription ?? '设备解码器异常'}',
        );
      }
      return;
    }
    final settings = context.settings;
    final masterEnabled = settings.autoSkipSponsors;
    final position = player.value.position.inMilliseconds / 1000.0;
    final behaviors = settings.categoryBehaviors;

    bool shouldMute = false;
    SponsorSegment? currentManual;

    for (final segment in _sponsorSegments) {
      if (segment.start >= segment.end) continue;
      if (position < segment.start || position >= segment.end) continue;

      final behavior = behaviors[segment.category] ?? CategoryBehavior.disabled;

      // Auto-skip
      if (masterEnabled && behavior == CategoryBehavior.autoSkip) {
        if (segment.actionType == 'skip' || segment.actionType == 'full') {
          if (_skippedSegmentUuids.add(segment.uuid)) {
            player.seekTo(Duration(milliseconds: (segment.end * 1000).round()));
            _displaySkipNotice(
              segment.category,
              action: '跳过',
              segmentStart: segment.start,
            );
            return;
          }
        }
      }

      // Mute
      if (masterEnabled && behavior == CategoryBehavior.mute) {
        shouldMute = true;
      }

      // Manual skip
      if (behavior == CategoryBehavior.manualSkip) {
        currentManual = segment;
      }
    }

    // Apply mute/unmute
    if (shouldMute && !_isMuted) {
      _isMuted = true;
      _preMuteVolume = player.value.volume;
      player.setVolume(0);
    } else if (!shouldMute && _isMuted) {
      _isMuted = false;
      player.setVolume(_preMuteVolume);
    }

    // Update manual skip segment
    if (_manualSkipSegment?.uuid != currentManual?.uuid) {
      setState(() => _manualSkipSegment = currentManual);
    }
  }

  void _displaySkipNotice(
    String category, {
    String? action,
    double segmentStart = 0,
  }) {
    _skipNoticeTimer?.cancel();
    final info = SponsorBlockService.allCategories[category];
    final name = info?.chineseName ?? category;
    setState(() {
      _showSkipNotice = true;
      _skipNoticeCategory = name;
      _skipNoticeAction = action ?? category;
      _skipNoticeSegmentStart = segmentStart;
    });
    _skipNoticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showSkipNotice = false);
    });
  }

  void _undoSkip() {
    final player = _player;
    if (player == null || _skipNoticeSegmentStart <= 0) return;
    player.seekTo(
      Duration(milliseconds: (_skipNoticeSegmentStart * 1000).round()),
    );
    _skippedSegmentUuids.removeWhere((uuid) {
      final seg = _sponsorSegments.firstWhere(
        (s) => s.uuid == uuid,
        orElse: () => _sponsorSegments.first,
      );
      return seg.start == _skipNoticeSegmentStart;
    });
    setState(() => _showSkipNotice = false);
  }

  void _attachSponsorListener(VideoPlayerController? controller) {
    _player?.removeListener(_checkSponsorSegments);
    controller?.addListener(_checkSponsorSegments);
  }

  Future<void> _loadPart(
    int index, {
    Future<_PreparedPlayback>? prepared,
  }) async {
    final detail = _detail;
    if (detail == null || index < 0 || index >= detail.parts.length) return;
    final generation = ++_loadGeneration;
    final stopwatch = Stopwatch()..start();
    setState(() {
      _loading = true;
      _error = null;
      _danmakuError = null;
      _danmaku = const [];
      _selectedPart = index;
      _hasFirstFrame = false;
    });
    VideoPlayerController? nextPlayer;
    unawaited(() async {
      try {
        final danmaku = await widget.service.danmaku(
          detail.parts[index].cid,
          durationSeconds: detail.parts[index].duration,
        );
        if (mounted && generation == _loadGeneration) {
          setState(() => _danmaku = danmaku);
        }
      } catch (error) {
        if (mounted && generation == _loadGeneration) {
          setState(() => _danmakuError = error.toString());
        }
      }
    }());
    try {
      _PreparedPlayback? ready;
      if (prepared != null) {
        try {
          ready = await prepared;
        } catch (_) {
          // The normal path below retries against the current domestic line.
        }
      }
      if (ready == null) {
        final source = await widget.service.play(
          detail.bvid,
          detail.parts[index].cid,
          quality: _playbackSettings.effectivePreferredQuality,
          codec: _playbackSettings.codec,
        );
        final player = await _preparePlayer(source);
        ready = (source: source, player: player);
      }
      final source = ready.source;
      nextPlayer = ready.player;
      final previous = _player;
      if (!mounted || generation != _loadGeneration) {
        await nextPlayer.dispose();
        return;
      }
      setState(() {
        _player = nextPlayer;
        _quality = source.quality;
        _availableQualities = source.availableQualities;
        _activeCodec = source.codec;
        _availableCodecs = source.availableCodecs;
        _currentSource = source;
        _loading = false;
      });
      _attachSponsorListener(nextPlayer);
      await previous?.dispose();
      await nextPlayer.play();
      _watchFirstFrame(nextPlayer, ++_frameGeneration, stopwatch);
      if (index == 0) {
        debugPrint(
          'Bili Lite route-to-player-ready: '
          '${_routeStopwatch.elapsedMilliseconds} ms; '
          'fastCid=${widget.summary.cid}',
        );
      }
    } catch (error) {
      await nextPlayer?.dispose();
      if (mounted && generation == _loadGeneration) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _loadGeneration && _loading) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openQualityPicker() async {
    if (_availableQualities.isEmpty || _loading) return;
    final selected = await showModalBottomSheet<VideoQuality>(
      context: context,
      backgroundColor: const Color(0xFF151923),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  '播放画质',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
                ),
                subtitle: Text('可选项以当前账号和视频实际支持为准'),
              ),
              for (final quality in _availableQualities)
                ListTile(
                  key: Key('quality-${quality.code}'),
                  selected: quality.code == _quality,
                  leading: const Icon(Icons.hd_outlined),
                  title: Text(videoQualityLabel(quality.code)),
                  subtitle: quality.label == videoQualityLabel(quality.code)
                      ? null
                      : Text(quality.label),
                  trailing: quality.code == _quality
                      ? const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF43C6E8),
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(quality),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && selected.code != _quality) {
      _playbackSettings = _playbackSettings.copyWith(
        preferredQuality: selected.code,
        powerSaving: selected.code > 64 ? false : _playbackSettings.powerSaving,
      );
      unawaited(_playbackSettingsStore.save(_playbackSettings));
      await _changeQuality(selected.code);
    }
  }

  Future<void> _changeQuality(int requestedQuality) async {
    final detail = _detail;
    if (detail == null || _player == null || _switchingPlayback) return;
    final part = detail.parts[_selectedPart];
    try {
      final source = await widget.service.play(
        detail.bvid,
        part.cid,
        quality: requestedQuality,
        codec: _playbackSettings.codec,
      );
      await _replacePlayback(source);
      if (source.quality != requestedQuality && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '当前账号或视频限制，实际切换为 ${videoQualityLabel(source.quality)}',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = '切换画质失败：$error');
      }
    }
  }

  Future<void> _changeCodec(VideoCodecPreference codec) async {
    if (codec == _playbackSettings.codec || _switchingPlayback) return;
    final previous = _playbackSettings;
    _playbackSettings = previous.copyWith(codec: codec);
    unawaited(_playbackSettingsStore.save(_playbackSettings));
    final detail = _detail;
    if (detail == null) return;
    try {
      final source = await widget.service.play(
        detail.bvid,
        detail.parts[_selectedPart].cid,
        quality: _quality,
        codec: codec,
      );
      await _replacePlayback(source);
      if (codec != VideoCodecPreference.auto &&
          source.codec != codec &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('当前画质不支持 ${videoCodecLabel(codec)}，已自动回退')),
        );
      }
    } catch (error) {
      _playbackSettings = previous;
      unawaited(_playbackSettingsStore.save(previous));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('切换视频编码失败：$error')));
      }
    }
  }

  Future<void> _changeDecodeMode(VideoDecodeMode mode) async {
    if (mode == VideoDecodeMode.auto) return;
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('当前使用 Media3 自动选择并回退解码器')));
    }
  }

  Future<void> _changeSpeed(double speed) async {
    _playbackSettings = _playbackSettings.copyWith(speed: speed);
    unawaited(_playbackSettingsStore.save(_playbackSettings));
    await _player?.setPlaybackSpeed(speed);
    if (mounted) setState(() {});
  }

  Future<void> _changePowerSaving(bool enabled) async {
    if (enabled == _playbackSettings.powerSaving || _switchingPlayback) return;
    _playbackSettings = _playbackSettings.copyWith(powerSaving: enabled);
    unawaited(_playbackSettingsStore.save(_playbackSettings));
    if (mounted) setState(() {});
    final requestedQuality = _playbackSettings.effectivePreferredQuality;
    if (_player != null && requestedQuality != _quality) {
      await _changeQuality(requestedQuality);
    }
  }

  Future<void> _replacePlayback(PlaySource source) async {
    final current = _player;
    if (current == null || _switchingPlayback) return;
    final wasPlaying = current.value.isPlaying;
    setState(() {
      _switchingPlayback = true;
      _error = null;
    });
    VideoPlayerController? nextPlayer;
    try {
      nextPlayer = await _preparePlayer(source);
      // Keep the old stream playing while the new domestic CDN stream is
      // prepared, then seek to its latest position to avoid a visible stall.
      await nextPlayer.seekTo(current.value.position);
      if (!mounted) {
        await nextPlayer.dispose();
        return;
      }
      setState(() {
        _player = nextPlayer;
        _quality = source.quality;
        _availableQualities = source.availableQualities;
        _activeCodec = source.codec;
        _availableCodecs = source.availableCodecs;
        _currentSource = source;
        _hasFirstFrame = false;
      });
      _attachSponsorListener(nextPlayer);
      await current.dispose();
      if (wasPlaying) await nextPlayer.play();
      _watchFirstFrame(nextPlayer, ++_frameGeneration, Stopwatch()..start());
    } catch (_) {
      await nextPlayer?.dispose();
      // The old player is still active — keep it playing and let the caller
      // handle the UI feedback without interrupting playback.
    } finally {
      if (mounted) setState(() => _switchingPlayback = false);
    }
  }

  Future<void> _loadComments({bool refresh = false}) async {
    final detail = _detail;
    if (detail == null || detail.aid <= 0 || _commentsLoading) return;
    final next = refresh ? 0 : _commentNext;
    setState(() {
      _commentsLoading = true;
      _commentsError = null;
      if (refresh) {
        _comments = const [];
        _commentNext = 0;
        _commentsHasMore = true;
      }
    });
    try {
      final page = await widget.service.comments(detail.aid, next: next);
      if (!mounted) return;
      setState(() {
        final existingIds = _comments.map((comment) => comment.id).toSet();
        _comments = [
          ..._comments,
          ...page.comments.where((comment) => existingIds.add(comment.id)),
        ];
        _commentNext = page.next;
        _commentTotal = page.total;
        _commentsHasMore = page.hasMore && page.next != next;
      });
    } catch (error) {
      if (mounted) setState(() => _commentsError = error.toString());
    } finally {
      if (mounted) setState(() => _commentsLoading = false);
    }
  }

  String _qualityLabel() => _quality > 0 ? videoQualityLabel(_quality) : 'WEB';

  Future<void> _openPlaybackSettings() async {
    final source = _currentSource;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF151923),
      isScrollControlled: true,
      builder: (sheetContext) => PlaybackSettingsSheet(
        settings: _playbackSettings,
        qualityLabel: _qualityLabel(),
        activeCodec: _activeCodec,
        availableCodecs: _availableCodecs,
        resolution: source == null || source.width <= 0
            ? ''
            : '${source.width}×${source.height}',
        lineHost: source == null ? '' : Uri.tryParse(source.url)?.host ?? '',
        onOpenQuality: () {
          Navigator.pop(sheetContext);
          unawaited(_openQualityPicker());
        },
        onCodecChanged: (value) {
          Navigator.pop(sheetContext);
          unawaited(_changeCodec(value));
        },
        onDecodeModeChanged: (value) {
          Navigator.pop(sheetContext);
          unawaited(_changeDecodeMode(value));
        },
        onSpeedChanged: (value) {
          Navigator.pop(sheetContext);
          unawaited(_changeSpeed(value));
        },
        onPowerSavingChanged: (value) {
          Navigator.pop(sheetContext);
          unawaited(_changePowerSaving(value));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final detail = _detail;
    final ownerMid = detail?.ownerMid ?? widget.summary.ownerMid;
    final ownerName = detail?.ownerName ?? widget.summary.ownerName;
    final ownerFace = detail?.ownerFace ?? widget.summary.ownerFace;
    final player = _PlayerSurface(
      player: _player,
      error: _error,
      posterUrl: detail?.coverUrl ?? widget.summary.coverUrl,
      onRetry: detail == null ? _loadDetail : () => _loadPart(_selectedPart),
      isFullscreen: _isFullscreen,
      onToggleFullscreen: () => _setFullscreen(!_isFullscreen),
      danmaku: _danmaku,
      danmakuError: _danmakuError,
      danmakuSettings: _danmakuSettings,
      onToggleDanmaku: () => _updateDanmakuSettings(
        _danmakuSettings.copyWith(enabled: !_danmakuSettings.enabled),
      ),
      onOpenDanmakuSettings: _openDanmakuSettings,
      onOpenPlaybackSettings: _openPlaybackSettings,
      showPoster: !_hasFirstFrame,
      switchingPlayback: _switchingPlayback,
      showSkipNotice: _showSkipNotice,
      skipNoticeCategory: _skipNoticeCategory,
      skipNoticeAction: _skipNoticeAction,
      onUndoSkip: _undoSkip,
      sponsorSegments: _sponsorSegments,
      categoryBehaviors: context.settings.categoryBehaviors,
      manualSkipSegment: _manualSkipSegment,
      onManualSkip: _manualSkipSegment != null
          ? () {
              final seg = _manualSkipSegment!;
              _skippedSegmentUuids.add(seg.uuid);
              _player?.seekTo(Duration(milliseconds: (seg.end * 1000).round()));
              _displaySkipNotice(
                seg.category,
                action: '跳过',
                segmentStart: seg.start,
              );
            }
          : null,
    );

    return PopScope<void>(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) unawaited(_setFullscreen(false));
      },
      child: Scaffold(
        appBar: _isFullscreen
            ? null
            : AppBar(
                title: const Text(
                  'Bili Lite',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
        body: _isFullscreen
            ? ColoredBox(
                color: Colors.black,
                child: Center(child: player),
              )
            : Column(
                children: [
                  player,
                  Material(
                    color: Theme.of(context).colorScheme.surface,
                    child: TabBar(
                      controller: _tabController,
                      onTap: (index) => _tabPageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOutCubic,
                      ),
                      indicatorColor: const Color(0xFFFB7299),
                      indicatorSize: TabBarIndicatorSize.label,
                      labelColor: const Color(0xFFFB7299),
                      unselectedLabelColor:
                          Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF818B9C)
                          : const Color(0xFF8E8E93),
                      labelStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      tabs: const [
                        Tab(text: '详情'),
                        Tab(text: '评论'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _tabPageController,
                      pageSnapping: false,
                      physics: ComfortableTabPagePhysics(
                        currentPage: () => _tabPageIndex,
                      ),
                      onPageChanged: (index) {
                        _tabPageIndex = index;
                        if (_tabController.index != index) {
                          _tabController.index = index;
                        }
                      },
                      children: [
                        VideoInfoTab(
                          detail: detail,
                          summary: widget.summary,
                          qualityLabel: _qualityLabel(),
                          onQualityTap: _openQualityPicker,
                          related: _related,
                          selectedPart: _selectedPart,
                          onPartSelected: _loadPart,
                          onRelatedTap: (video) =>
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute<void>(
                                  builder: (_) => VideoPage(
                                    service: widget.service,
                                    summary: video,
                                  ),
                                ),
                              ),
                          onOwnerTap: ownerMid > 0
                              ? () => unawaited(
                                  _openOwnerSpace(
                                    mid: ownerMid,
                                    name: ownerName,
                                    face: ownerFace,
                                  ),
                                )
                              : null,
                        ),
                        _CommentsTab(
                          comments: _comments,
                          commentTotal: _commentTotal,
                          commentsLoading: _commentsLoading,
                          commentsError: _commentsError,
                          commentsHasMore: _commentsHasMore,
                          onLoadMoreComments: _loadComments,
                          service: widget.service,
                          aid: _detail?.aid ?? 0,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _SegmentMarkerPainter extends CustomPainter {
  _SegmentMarkerPainter({
    required this.segments,
    required this.behaviors,
    required this.durationMs,
    required this.trackHeight,
  });

  final List<SponsorSegment> segments;
  final Map<String, CategoryBehavior> behaviors;
  final int durationMs;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (durationMs <= 0) return;
    final trackTop = (size.height - trackHeight) / 2;

    for (final segment in segments) {
      if (segment.start >= segment.end) continue;
      final behavior = behaviors[segment.category] ?? CategoryBehavior.disabled;
      if (behavior == CategoryBehavior.disabled) continue;

      final category = SponsorBlockService.allCategories[segment.category];
      final color = category?.color ?? const Color(0xFF607080);

      final durationSec = durationMs / 1000.0;
      final left = (segment.start / durationSec) * size.width;
      final right = (segment.end / durationSec) * size.width;
      final width = (right - left).clamp(1.0, size.width);

      canvas.drawRect(
        Rect.fromLTWH(left, trackTop, width, trackHeight),
        Paint()..color = color.withValues(alpha: 0.7),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentMarkerPainter oldDelegate) {
    return segments != oldDelegate.segments ||
        behaviors != oldDelegate.behaviors ||
        durationMs != oldDelegate.durationMs;
  }
}

String formatVideoPublishDate(int unixSeconds) {
  if (unixSeconds <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(
    unixSeconds * 1000,
  ).toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.year}-${twoDigits(date.month)}-${twoDigits(date.day)}';
}

class VideoInfoTab extends StatelessWidget {
  const VideoInfoTab({
    super.key,
    required this.detail,
    required this.summary,
    required this.qualityLabel,
    required this.onQualityTap,
    required this.related,
    required this.selectedPart,
    required this.onPartSelected,
    required this.onRelatedTap,
    required this.onOwnerTap,
  });

  final VideoDetail? detail;
  final VideoSummary summary;
  final String qualityLabel;
  final VoidCallback onQualityTap;
  final List<VideoSummary> related;
  final int selectedPart;
  final ValueChanged<int> onPartSelected;
  final ValueChanged<VideoSummary> onRelatedTap;
  final VoidCallback? onOwnerTap;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 36),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      detail?.title ?? summary.title,
                      style: const TextStyle(
                        fontSize: 20,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Material(
                    color: const Color(0x1A43C6E8),
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const Key('quality-picker'),
                      onTap: onQualityTap,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 5, 4, 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0x3343C6E8)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              qualityLabel,
                              style: const TextStyle(
                                color: Color(0xFF71D7EF),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Icon(
                              Icons.arrow_drop_down_rounded,
                              color: Color(0xFF71D7EF),
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _VideoOwnerLink(
                name: detail?.ownerName ?? summary.ownerName,
                face: detail?.ownerFace ?? summary.ownerFace,
                onTap: onOwnerTap,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _Meta(
                    icon: Icons.play_arrow_rounded,
                    text: formatCount(detail?.viewCount ?? summary.viewCount),
                  ),
                  if (detail != null) ...[
                    _Meta(
                      icon: Icons.subtitles_outlined,
                      text: formatCount(detail!.danmakuCount),
                    ),
                    _Meta(
                      icon: Icons.star_border_rounded,
                      text: formatCount(detail!.favoriteCount),
                    ),
                    _Meta(
                      icon: Icons.thumb_up_alt_outlined,
                      text: formatCount(detail!.likeCount),
                    ),
                    _Meta(
                      icon: Icons.monetization_on_outlined,
                      text: formatCount(detail!.coinCount),
                    ),
                    _Meta(
                      icon: Icons.share_outlined,
                      text: formatCount(detail!.shareCount),
                    ),
                    _Meta(
                      icon: Icons.mode_comment_outlined,
                      text: formatCount(detail!.replyCount),
                    ),
                  ],
                ],
              ),
              if (detail != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    if (detail!.publishTime > 0)
                      _Meta(
                        icon: Icons.calendar_today_outlined,
                        text: formatVideoPublishDate(detail!.publishTime),
                      ),
                    if (detail!.categoryName.isNotEmpty)
                      _Meta(
                        icon: Icons.category_outlined,
                        text: detail!.categoryName,
                      ),
                    if (detail!.bvid.isNotEmpty)
                      _Meta(icon: Icons.tag_rounded, text: detail!.bvid),
                  ],
                ),
              ],
              if (detail != null && detail!.parts.length > 1) ...[
                const SizedBox(height: 24),
                const Text(
                  '选集',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 42,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: detail!.parts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) => ChoiceChip(
                      selected: index == selectedPart,
                      onSelected: (_) => onPartSelected(index),
                      label: Text(
                        'P${detail!.parts[index].page} ${detail!.parts[index].title}',
                      ),
                    ),
                  ),
                ),
              ],
              if (detail?.description.isNotEmpty ?? false) ...[
                const SizedBox(height: 24),
                Text(
                  detail!.description,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFA4ADBA)
                        : const Color(0xFF6B7280),
                    height: 1.7,
                    fontSize: 13,
                  ),
                ),
              ],
              if (related.isNotEmpty) ...[
                const SizedBox(height: 30),
                const Text(
                  '相关推荐',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: related.take(6).length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 16,
                    childAspectRatio: 0.95,
                  ),
                  itemBuilder: (context, index) {
                    final video = related[index];
                    return VideoCard(
                      video: video,
                      onTap: () => onRelatedTap(video),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CommentsTab extends StatefulWidget {
  const _CommentsTab({
    required this.comments,
    required this.commentTotal,
    required this.commentsLoading,
    required this.commentsError,
    required this.commentsHasMore,
    required this.onLoadMoreComments,
    required this.service,
    required this.aid,
  });

  final List<VideoComment> comments;
  final int commentTotal;
  final bool commentsLoading;
  final String? commentsError;
  final bool commentsHasMore;
  final VoidCallback onLoadMoreComments;
  final BiliService service;
  final int aid;

  @override
  State<_CommentsTab> createState() => _CommentsTabState();
}

class _CommentsTabState extends State<_CommentsTab> {
  final _scrollController = ScrollController();
  bool _showHidden = false;
  int _lastMinLevel = 0;
  VideoComment? _openedReplies;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final minLevel = context.settings.minCommentLevel;
    if (_lastMinLevel != minLevel) {
      _lastMinLevel = minLevel;
      _showHidden = false;
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 700) {
      widget.onLoadMoreComments();
    }
  }

  void _openReplies(VideoComment comment) {
    setState(() => _openedReplies = comment);
  }

  @override
  Widget build(BuildContext context) {
    final openedReplies = _openedReplies;
    if (openedReplies != null) {
      return PopScope<void>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _openedReplies = null);
        },
        child: CommentRepliesPanel(
          key: ValueKey('inline-replies-${openedReplies.id}'),
          root: openedReplies,
          loadPage: (page) => widget.service.commentReplies(
            widget.aid,
            openedReplies.id,
            page: page,
          ),
          onBack: () => setState(() => _openedReplies = null),
        ),
      );
    }

    final settings = context.settings;
    final minLevel = settings.minCommentLevel;

    // Filter comments by level (first-level only, not replies).
    List<VideoComment> visibleComments;
    int hiddenCount;
    if (minLevel > 0 && !_showHidden) {
      visibleComments = widget.comments
          .where((c) => c.level > minLevel)
          .toList();
      hiddenCount = widget.comments.length - visibleComments.length;
    } else {
      visibleComments = widget.comments;
      hiddenCount = 0;
    }

    return ListView(
      key: const Key('comments-tab'),
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 36),
      children: [
        if (hiddenCount > 0)
          _HiddenCommentBanner(
            count: hiddenCount,
            minLevel: minLevel,
            onShow: () => setState(() => _showHidden = true),
          ),
        CommentsSection(
          comments: visibleComments,
          total: widget.commentTotal,
          loading: widget.commentsLoading,
          error: widget.commentsError,
          hasMore: widget.commentsHasMore,
          onLoadMore: widget.onLoadMoreComments,
          onOpenReplies: _openReplies,
        ),
      ],
    );
  }
}

class _HiddenCommentBanner extends StatelessWidget {
  const _HiddenCommentBanner({
    required this.count,
    required this.minLevel,
    required this.onShow,
  });

  final int count;
  final int minLevel;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: const Color(0xFF1E2430),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onShow,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.visibility_off_rounded,
                  size: 18,
                  color: Color(0xFF929CAC),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0xFF929CAC)
                            : const Color(0xFF8E8E93),
                        fontSize: 13,
                      ),
                      children: [
                        TextSpan(text: '已隐藏 $count 条'),
                        TextSpan(
                          text: ' Lv$minLevel 及以下 ',
                          style: const TextStyle(
                            color: Color(0xFFFB8EAC),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const TextSpan(text: '评论'),
                      ],
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Color(0xFF697383),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerSurface extends StatelessWidget {
  const _PlayerSurface({
    required this.player,
    required this.error,
    required this.posterUrl,
    required this.onRetry,
    required this.isFullscreen,
    required this.onToggleFullscreen,
    required this.danmaku,
    required this.danmakuError,
    required this.danmakuSettings,
    required this.onToggleDanmaku,
    required this.onOpenDanmakuSettings,
    required this.onOpenPlaybackSettings,
    required this.showPoster,
    required this.switchingPlayback,
    required this.showSkipNotice,
    required this.skipNoticeCategory,
    required this.skipNoticeAction,
    this.onUndoSkip,
    required this.sponsorSegments,
    required this.categoryBehaviors,
    this.manualSkipSegment,
    this.onManualSkip,
  });

  final VideoPlayerController? player;
  final String? error;
  final String posterUrl;
  final VoidCallback onRetry;
  final bool isFullscreen;
  final VoidCallback onToggleFullscreen;
  final List<DanmakuItem> danmaku;
  final String? danmakuError;
  final DanmakuSettings danmakuSettings;
  final VoidCallback onToggleDanmaku;
  final VoidCallback onOpenDanmakuSettings;
  final VoidCallback onOpenPlaybackSettings;
  final bool showPoster;
  final bool switchingPlayback;
  final bool showSkipNotice;
  final String skipNoticeCategory;
  final String skipNoticeAction;
  final VoidCallback? onUndoSkip;
  final List<SponsorSegment> sponsorSegments;
  final Map<String, CategoryBehavior> categoryBehaviors;
  final SponsorSegment? manualSkipSegment;
  final VoidCallback? onManualSkip;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (player != null && player!.value.isInitialized)
              Center(
                child: AspectRatio(
                  aspectRatio: player!.value.aspectRatio > 0
                      ? player!.value.aspectRatio
                      : 16 / 9,
                  child: VideoPlayer(player!),
                ),
              ),
            if (showPoster)
              posterUrl.isEmpty
                  ? const _PlayerLoadingPlaceholder()
                  : CachedNetworkImage(
                      imageUrl: posterUrl,
                      fit: BoxFit.contain,
                      httpHeaders: const {
                        'Referer': 'https://www.bilibili.com/',
                      },
                      placeholder: (_, _) => const _PlayerLoadingPlaceholder(),
                      errorWidget: (_, _, _) =>
                          const _PlayerLoadingPlaceholder(),
                      fadeOutDuration: const Duration(milliseconds: 150),
                      memCacheWidth: 720,
                    ),
            if (player != null)
              DanmakuOverlay(
                controller: player!,
                items: danmaku,
                settings: danmakuSettings,
              ),
            if (danmakuError != null && danmakuSettings.enabled)
              Positioned(
                left: 8,
                top: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xAA000000),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    child: Text(
                      '弹幕加载失败',
                      style: TextStyle(color: Color(0xFFFFA0B5), fontSize: 9),
                    ),
                  ),
                ),
              ),
            if (error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFFF8BA3),
                        size: 36,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        error!,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        onPressed: onRetry,
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                ),
              ),
            if (error == null && player != null)
              _PlaybackControls(
                player: player!,
                isFullscreen: isFullscreen,
                onToggleFullscreen: onToggleFullscreen,
                danmakuSettings: danmakuSettings,
                onToggleDanmaku: onToggleDanmaku,
                onOpenDanmakuSettings: onOpenDanmakuSettings,
                onOpenPlaybackSettings: onOpenPlaybackSettings,
                sponsorSegments: sponsorSegments,
                categoryBehaviors: categoryBehaviors,
              ),
            if (switchingPlayback)
              const Positioned(
                right: 10,
                top: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xB3000000),
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    child: Text('切换播放线路…', style: TextStyle(fontSize: 10)),
                  ),
                ),
              ),
            if (showSkipNotice)
              Positioned(
                left: 12,
                top: 12,
                child: AnimatedOpacity(
                  opacity: showSkipNotice ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: Material(
                    color: const Color(0xCC1A1F2E),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.skip_next_rounded,
                            size: 16,
                            color: Color(0xFFFB8EAC),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '已$skipNoticeAction $skipNoticeCategory',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (onUndoSkip != null) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: onUndoSkip,
                              child: const Text(
                                '撤销',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF43C6E8),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (manualSkipSegment != null && onManualSkip != null)
              Positioned(
                right: 12,
                bottom: 50,
                child: Material(
                  color: const Color(0xCC1A1F2E),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: onManualSkip,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.skip_next_rounded,
                            size: 16,
                            color: Color(0xFFFB8EAC),
                          ),
                          SizedBox(width: 4),
                          Text(
                            '跳过',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlayerLoadingPlaceholder extends StatelessWidget {
  const _PlayerLoadingPlaceholder();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF10131A),
    child: Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

class _PlaybackControls extends StatefulWidget {
  const _PlaybackControls({
    required this.player,
    required this.isFullscreen,
    required this.onToggleFullscreen,
    required this.danmakuSettings,
    required this.onToggleDanmaku,
    required this.onOpenDanmakuSettings,
    required this.onOpenPlaybackSettings,
    required this.sponsorSegments,
    required this.categoryBehaviors,
  });

  final VideoPlayerController player;
  final bool isFullscreen;
  final VoidCallback onToggleFullscreen;
  final DanmakuSettings danmakuSettings;
  final VoidCallback onToggleDanmaku;
  final VoidCallback onOpenDanmakuSettings;
  final VoidCallback onOpenPlaybackSettings;
  final List<SponsorSegment> sponsorSegments;
  final Map<String, CategoryBehavior> categoryBehaviors;

  @override
  State<_PlaybackControls> createState() => _PlaybackControlsState();
}

class _PlaybackControlsState extends State<_PlaybackControls> {
  bool _showControls = true;
  Timer? _hideTimer;
  bool _dragging = false;
  double _dragValue = 0;
  late bool _lastPlaying;

  @override
  void initState() {
    super.initState();
    _lastPlaying = widget.player.value.isPlaying;
    widget.player.addListener(_onPlayerStateChange);
    _startHideTimer();
  }

  @override
  void didUpdateWidget(covariant _PlaybackControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player == widget.player) return;
    oldWidget.player.removeListener(_onPlayerStateChange);
    widget.player.addListener(_onPlayerStateChange);
    _lastPlaying = widget.player.value.isPlaying;
    if (_lastPlaying) {
      _startHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.player.removeListener(_onPlayerStateChange);
    super.dispose();
  }

  void _onPlayerStateChange() {
    final isPlaying = widget.player.value.isPlaying;
    if (isPlaying == _lastPlaying) return;
    _lastPlaying = isPlaying;
    if (isPlaying) {
      _startHideTimer();
    } else {
      _hideTimer?.cancel();
      if (!mounted) return;
      setState(() => _showControls = true);
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || !widget.player.value.isPlaying) return;
      setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    if (_showControls) {
      _hideTimer?.cancel();
      setState(() => _showControls = false);
    } else {
      setState(() => _showControls = true);
      if (widget.player.value.isPlaying) _startHideTimer();
    }
  }

  void _togglePlayPause() {
    if (widget.player.value.isPlaying) {
      widget.player.pause();
    } else {
      widget.player.play();
    }
  }

  void _startDrag() {
    _dragging = true;
    _dragValue = widget.player.value.position.inMilliseconds.toDouble();
  }

  void _endDrag() {
    _dragging = false;
    widget.player.seekTo(Duration(milliseconds: _dragValue.round()));
  }

  void _showControlsForSurfaceDrag() {
    _hideTimer?.cancel();
    if (!_showControls) setState(() => _showControls = true);
  }

  void _updateSurfacePreview(Duration? position) {
    if (!mounted) return;
    setState(() {
      _dragging = position != null;
      if (position != null) {
        _dragValue = position.inMilliseconds.toDouble();
      }
    });
  }

  static String _formatTime(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // Full-area gesture detector
        Positioned.fill(
          child: PlayerSeekGestureLayer(
            currentPosition: () => widget.player.value.position,
            videoDuration: () => widget.player.value.duration,
            isPlaying: () => widget.player.value.isPlaying,
            onSeek: widget.player.seekTo,
            onPreviewChanged: _updateSurfacePreview,
            onPause: widget.player.pause,
            onPlay: widget.player.play,
            onTap: _toggleControls,
            onTogglePlayPause: _togglePlayPause,
            onDragStart: _showControlsForSurfaceDrag,
            child: AnimatedOpacity(
              opacity: _showControls ? 0 : 1,
              duration: const Duration(milliseconds: 200),
              child: Center(
                child:
                    widget.player.value.isPlaying ||
                        widget.player.value.isBuffering
                    ? const SizedBox.shrink()
                    : const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0x99000000),
                          shape: BoxShape.circle,
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: Icon(Icons.play_arrow_rounded, size: 34),
                        ),
                      ),
              ),
            ),
          ),
        ),
        // Controls bar
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            ignoring: !_showControls,
            child: AnimatedOpacity(
              opacity: _showControls ? 1 : 0,
              duration: const Duration(milliseconds: 200),
              child: !_showControls
                  ? const SizedBox.shrink()
                  : Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0x99000000), Colors.transparent],
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(8, 24, 8, 6),
                      child: ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: widget.player,
                        builder: (context, playerValue, _) {
                          final durationMs =
                              playerValue.duration.inMilliseconds;
                          final max = durationMs > 0
                              ? durationMs.toDouble()
                              : 1.0;
                          final sliderValue = _dragging
                              ? _dragValue
                              : playerValue.position.inMilliseconds
                                    .clamp(0, durationMs > 0 ? durationMs : 1)
                                    .toDouble();
                          final displayedPosition = _dragging
                              ? Duration(milliseconds: _dragValue.round())
                              : playerValue.position;
                          return Row(
                            children: [
                              // Current time
                              SizedBox(
                                width: 42,
                                child: Text(
                                  _formatTime(displayedPosition),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              // Slider
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: _SegmentMarkerPainter(
                                          segments: widget.sponsorSegments,
                                          behaviors: widget.categoryBehaviors,
                                          durationMs: durationMs,
                                          trackHeight: 3,
                                        ),
                                      ),
                                    ),
                                    SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3,
                                        thumbShape: const RoundSliderThumbShape(
                                          enabledThumbRadius: 6,
                                        ),
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                              overlayRadius: 14,
                                            ),
                                      ),
                                      child: Slider(
                                        value: sliderValue,
                                        max: max,
                                        activeColor: const Color(0xFFFB7299),
                                        inactiveColor: const Color(0x55FFFFFF),
                                        onChangeStart: (_) => _startDrag(),
                                        onChanged: (next) {
                                          _dragValue = next;
                                          setState(() {});
                                        },
                                        onChangeEnd: (_) => _endDrag(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Total time
                              SizedBox(
                                width: 42,
                                child: Text(
                                  _formatTime(playerValue.duration),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 2),
                              // Danmaku
                              _CompactButton(
                                onTap: widget.onToggleDanmaku,
                                child: Text(
                                  '弹',
                                  style: TextStyle(
                                    color: widget.danmakuSettings.enabled
                                        ? const Color(0xFFFB7299)
                                        : Colors.white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              _CompactButton(
                                onTap: widget.onOpenPlaybackSettings,
                                child: const Icon(
                                  Icons.settings_rounded,
                                  color: Colors.white70,
                                  size: 16,
                                ),
                              ),
                              _CompactButton(
                                onTap: widget.onToggleFullscreen,
                                child: Icon(
                                  widget.isFullscreen
                                      ? Icons.fullscreen_exit_rounded
                                      : Icons.fullscreen_rounded,
                                  color: Colors.white70,
                                  size: 18,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CompactButton extends StatelessWidget {
  const _CompactButton({required this.onTap, required this.child});
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Center(child: child),
      ),
    );
  }
}

class PlaybackSettingsSheet extends StatelessWidget {
  const PlaybackSettingsSheet({
    super.key,
    required this.settings,
    required this.qualityLabel,
    required this.activeCodec,
    required this.availableCodecs,
    required this.resolution,
    required this.lineHost,
    required this.onOpenQuality,
    required this.onCodecChanged,
    required this.onDecodeModeChanged,
    required this.onSpeedChanged,
    required this.onPowerSavingChanged,
  });

  final PlaybackSettings settings;
  final String qualityLabel;
  final VideoCodecPreference activeCodec;
  final List<VideoCodecPreference> availableCodecs;
  final String resolution;
  final String lineHost;
  final VoidCallback onOpenQuality;
  final ValueChanged<VideoCodecPreference> onCodecChanged;
  final ValueChanged<VideoDecodeMode> onDecodeModeChanged;
  final ValueChanged<double> onSpeedChanged;
  final ValueChanged<bool> onPowerSavingChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = isDark
        ? const Color(0xFF8D97A8)
        : const Color(0xFF6B7280);
    final dimColor = isDark ? const Color(0xFF7D8798) : const Color(0xFF9CA3AF);

    final codecChoices = [
      VideoCodecPreference.auto,
      ...VideoCodecPreference.values.where(
        (value) =>
            value != VideoCodecPreference.auto &&
            availableCodecs.contains(value),
      ),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '播放设置',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              [
                qualityLabel,
                if (resolution.isNotEmpty) resolution,
                videoCodecLabel(activeCodec),
                videoDecodeModeLabel(settings.decodeMode),
              ].join(' · '),
              style: TextStyle(color: mutedColor),
            ),
            SwitchListTile(
              key: const Key('power-saving-playback'),
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.battery_saver_rounded),
              title: const Text('省电播放'),
              subtitle: const Text('限制到 720P，并优先使用兼容性更好的 H.264'),
              value: settings.powerSaving,
              onChanged: onPowerSavingChanged,
            ),
            const Divider(),
            const SizedBox(height: 14),
            ListTile(
              key: const Key('playback-quality-row'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.hd_rounded),
              title: const Text('清晰度'),
              subtitle: const Text('按当前账号与视频实际可用画质切换'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(qualityLabel),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: onOpenQuality,
            ),
            const Divider(),
            _PlaybackChoiceSection<VideoCodecPreference>(
              title: '视频编码',
              subtitle: 'H.264 兼容性最好；H.265 / AV1 更省流量但依赖设备支持',
              values: codecChoices,
              selected: settings.codec,
              label: videoCodecLabel,
              keyFor: (value) => 'codec-${value.name}',
              onSelected: onCodecChanged,
            ),
            const SizedBox(height: 16),
            _PlaybackChoiceSection<VideoDecodeMode>(
              title: '解码方式',
              subtitle: 'Media3 会自动选择硬件解码，并在异常时安全回退',
              values: const [VideoDecodeMode.auto],
              selected: settings.decodeMode,
              label: videoDecodeModeLabel,
              keyFor: (value) => 'decode-${value.name}',
              onSelected: onDecodeModeChanged,
            ),
            const SizedBox(height: 16),
            _PlaybackChoiceSection<double>(
              title: '播放速度',
              subtitle: '切换后立即生效并记住',
              values: const [0.5, 0.75, 1, 1.25, 1.5, 2],
              selected: settings.speed,
              label: (value) => value == 1 ? '正常' : '$value×',
              keyFor: (value) => 'speed-$value',
              onSelected: onSpeedChanged,
            ),
            if (lineHost.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                children: [
                  Icon(Icons.route_rounded, size: 16, color: dimColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '当前线路（B站国内接口返回）：$lineHost',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: dimColor, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlaybackChoiceSection<T> extends StatelessWidget {
  const _PlaybackChoiceSection({
    required this.title,
    required this.subtitle,
    required this.values,
    required this.selected,
    required this.label,
    required this.keyFor,
    required this.onSelected,
  });

  final String title;
  final String subtitle;
  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final String Function(T value) keyFor;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dimColor = isDark ? const Color(0xFF7D8798) : const Color(0xFF9CA3AF);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 3),
        Text(subtitle, style: TextStyle(color: dimColor, fontSize: 11)),
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 7,
          children: [
            for (final value in values)
              ChoiceChip(
                key: Key(keyFor(value)),
                selected: value == selected,
                label: Text(label(value)),
                onSelected: (_) => onSelected(value),
              ),
          ],
        ),
      ],
    );
  }
}

class _VideoOwnerLink extends StatelessWidget {
  const _VideoOwnerLink({
    required this.name,
    required this.face,
    required this.onTap,
  });

  final String name;
  final String face;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF151923) : const Color(0xFFF2F2F7),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('video-owner-link'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          child: Row(
            children: [
              ClipOval(
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: face.isEmpty
                      ? const ColoredBox(
                          color: Color(0xFF242A36),
                          child: Icon(
                            Icons.person_rounded,
                            color: Color(0xFF929CAC),
                            size: 22,
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: face,
                          fit: BoxFit.cover,
                          memCacheWidth: 120,
                          placeholder: (_, _) =>
                              const ColoredBox(color: Color(0xFF242A36)),
                          errorWidget: (_, _, _) => const ColoredBox(
                            color: Color(0xFF242A36),
                            child: Icon(Icons.person_rounded),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? '未知 UP 主' : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      onTap == null ? '暂无空间信息' : '查看 UP 主空间',
                      style: const TextStyle(
                        color: Color(0xFF818B9C),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF818B9C),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metaColor = isDark
        ? const Color(0xFF818B9C)
        : const Color(0xFF6B7280);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: metaColor),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(color: metaColor, fontSize: 12)),
      ],
    );
  }
}
