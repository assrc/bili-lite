import 'dart:async';

import 'package:flutter/material.dart';

/// Handles gestures on the video picture: horizontal scrubbing and
/// position-aware, repeated double-tap seeking.
class PlayerSeekGestureLayer extends StatefulWidget {
  const PlayerSeekGestureLayer({
    super.key,
    required this.currentPosition,
    required this.videoDuration,
    required this.isPlaying,
    required this.onSeek,
    required this.onPreviewChanged,
    required this.onPause,
    required this.onPlay,
    required this.onTap,
    required this.onTogglePlayPause,
    required this.child,
    this.onDragStart,
  });

  final ValueGetter<Duration> currentPosition;
  final ValueGetter<Duration> videoDuration;
  final ValueGetter<bool> isPlaying;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration?> onPreviewChanged;
  final VoidCallback onPause;
  final VoidCallback onPlay;
  final VoidCallback onTap;
  final VoidCallback onTogglePlayPause;
  final VoidCallback? onDragStart;
  final Widget child;

  @override
  State<PlayerSeekGestureLayer> createState() => _PlayerSeekGestureLayerState();
}

enum _SeekDirection { backward, forward }

class _PlayerSeekGestureLayerState extends State<PlayerSeekGestureLayer> {
  static const _sequenceTimeout = Duration(milliseconds: 850);
  static const _tapSeekSteps = [5, 10, 20, 30];

  Timer? _sequenceTimer;
  Offset? _doubleTapPosition;
  _SeekDirection? _sequenceDirection;
  Duration? _sequenceAnchor;
  int _sequenceIndex = 0;
  int? _tapOverlaySeconds;

  bool _dragging = false;
  bool _resumeAfterDrag = false;
  double _dragDistance = 0;
  Duration _dragAnchor = Duration.zero;
  Duration _dragTarget = Duration.zero;

  @override
  void dispose() {
    _sequenceTimer?.cancel();
    super.dispose();
  }

  static Duration _clampPosition(Duration value, Duration duration) {
    final durationMs = duration.inMilliseconds;
    if (durationMs <= 0) return Duration.zero;
    return Duration(milliseconds: value.inMilliseconds.clamp(0, durationMs));
  }

  static Duration _swipeRange(Duration duration) {
    final seconds = duration.inSeconds;
    if (seconds <= 0) return Duration.zero;
    if (seconds <= 60) return duration;
    return Duration(seconds: (seconds * 0.15).round().clamp(60, 300));
  }

  static int _secondsForTapIndex(int index) {
    if (index < _tapSeekSteps.length) return _tapSeekSteps[index];
    return _tapSeekSteps.last + (index - _tapSeekSteps.length + 1) * 10;
  }

  void _clearTapSequence({bool rebuild = true}) {
    _sequenceTimer?.cancel();
    _sequenceTimer = null;
    _sequenceDirection = null;
    _sequenceAnchor = null;
    _sequenceIndex = 0;
    _tapOverlaySeconds = null;
    if (rebuild && mounted) setState(() {});
  }

  void _handleDoubleTap(BoxConstraints constraints) {
    final position = _doubleTapPosition;
    if (position == null || constraints.maxWidth <= 0) return;
    final fraction = position.dx / constraints.maxWidth;
    if (fraction >= 0.4 && fraction <= 0.6) {
      _clearTapSequence(rebuild: false);
      widget.onTogglePlayPause();
      setState(() {});
      return;
    }
    _seekFromDoubleTap(
      fraction < 0.4 ? _SeekDirection.backward : _SeekDirection.forward,
    );
  }

  void _seekFromDoubleTap(_SeekDirection direction) {
    final duration = widget.videoDuration();
    if (duration <= Duration.zero) return;
    final continuing =
        _sequenceTimer?.isActive == true &&
        _sequenceDirection == direction &&
        _sequenceAnchor != null;
    if (!continuing) {
      _sequenceAnchor = widget.currentPosition();
      _sequenceIndex = 0;
    } else {
      _sequenceIndex += 1;
    }
    _sequenceDirection = direction;

    final seconds = _secondsForTapIndex(_sequenceIndex);
    final signedSeconds = direction == _SeekDirection.forward
        ? seconds
        : -seconds;
    final target = _clampPosition(
      _sequenceAnchor! + Duration(seconds: signedSeconds),
      duration,
    );
    final actualSeconds = (target - _sequenceAnchor!).inSeconds;
    widget.onSeek(target);

    _sequenceTimer?.cancel();
    _sequenceTimer = Timer(_sequenceTimeout, _clearTapSequence);
    setState(() => _tapOverlaySeconds = actualSeconds);
  }

  void _handleDragStart(DragStartDetails details) {
    final duration = widget.videoDuration();
    if (duration <= Duration.zero) return;
    _clearTapSequence(rebuild: false);
    _dragging = true;
    _dragDistance = 0;
    _dragAnchor = _clampPosition(widget.currentPosition(), duration);
    _dragTarget = _dragAnchor;
    _resumeAfterDrag = widget.isPlaying();
    if (_resumeAfterDrag) widget.onPause();
    widget.onDragStart?.call();
    widget.onPreviewChanged(_dragTarget);
    setState(() {});
  }

  void _handleDragUpdate(
    DragUpdateDetails details,
    BoxConstraints constraints,
  ) {
    if (!_dragging || constraints.maxWidth <= 0) return;
    final duration = widget.videoDuration();
    _dragDistance += details.delta.dx;
    final range = _swipeRange(duration);
    final offsetMs =
        range.inMilliseconds * (_dragDistance / constraints.maxWidth);
    _dragTarget = _clampPosition(
      _dragAnchor + Duration(milliseconds: offsetMs.round()),
      duration,
    );
    widget.onPreviewChanged(_dragTarget);
    setState(() {});
  }

  void _handleDragEnd() {
    if (!_dragging) return;
    final target = _dragTarget;
    final shouldResume = _resumeAfterDrag;
    setState(() => _dragging = false);
    widget.onSeek(target);
    widget.onPreviewChanged(null);
    if (shouldResume) widget.onPlay();
  }

  void _handleDragCancel() {
    if (!_dragging) return;
    final shouldResume = _resumeAfterDrag;
    setState(() => _dragging = false);
    widget.onPreviewChanged(null);
    if (shouldResume) widget.onPlay();
  }

  static String _formatTime(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            onDoubleTapDown: (details) =>
                _doubleTapPosition = details.localPosition,
            onDoubleTap: () => _handleDoubleTap(constraints),
            onHorizontalDragStart: _handleDragStart,
            onHorizontalDragUpdate: (details) =>
                _handleDragUpdate(details, constraints),
            onHorizontalDragEnd: (_) => _handleDragEnd(),
            onHorizontalDragCancel: _handleDragCancel,
            child: widget.child,
          ),
          if (_tapOverlaySeconds != null)
            IgnorePointer(
              child: Align(
                alignment: _tapOverlaySeconds! < 0
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Container(
                  key: Key(
                    _tapOverlaySeconds! < 0
                        ? 'player-seek-backward-overlay'
                        : 'player-seek-forward-overlay',
                  ),
                  width: constraints.maxWidth * 0.36,
                  height: double.infinity,
                  color: const Color(0x42000000),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _tapOverlaySeconds! < 0
                            ? Icons.fast_rewind_rounded
                            : Icons.fast_forward_rounded,
                        color: Colors.white,
                        size: 32,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_tapOverlaySeconds! > 0 ? '+' : ''}'
                        '$_tapOverlaySeconds 秒',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (_dragging)
            IgnorePointer(
              child: Center(
                child: DecoratedBox(
                  key: const Key('player-seek-preview-overlay'),
                  decoration: BoxDecoration(
                    color: const Color(0xCC11151E),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _dragTarget < _dragAnchor
                              ? Icons.fast_rewind_rounded
                              : Icons.fast_forward_rounded,
                          color: const Color(0xFFFB7299),
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_formatTime(_dragTarget)} / '
                          '${_formatTime(widget.videoDuration())}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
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
    );
  }
}
