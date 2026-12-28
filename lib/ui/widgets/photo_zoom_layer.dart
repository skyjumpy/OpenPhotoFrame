import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';
import 'photo_slide.dart';

/// Touch layer of the slideshow, including zoom.
///
/// Not zoomed: tap left/right edge or swipe to navigate, tap the center to
/// open the settings, pinch anywhere or double tap the center to zoom in,
/// long press anywhere for the actions of the photo.
///
/// Videos can't be zoomed.
///
/// Zoomed: drag to move around, pinch to change the zoom, tap to zoom out.
/// After [idleTimeout] without a touch the photo zooms out by itself, so an
/// unattended frame always returns to the slideshow.
///
/// Invisible until zoomed. While zoomed it draws [photo] on black above
/// everything else, so the (expensive) blurred slides stay untouched.
class PhotoZoomLayer extends StatefulWidget {
  const PhotoZoomLayer({
    super.key,
    required this.photo,
    required this.screenSize,
    required this.onNext,
    required this.onPrevious,
    required this.onOpenSettings,
    required this.onLongPress,
    required this.onZoomStart,
    required this.onZoomEnd,
    this.fit = PhotoFit.whole,
    this.idleTimeout = const Duration(minutes: 1),
  });

  final PhotoEntry photo;

  /// Screen size in physical pixels, as used for the slides.
  final Size screenSize;

  /// How the slide shows [photo]. The cropped parts of a photo that fills the
  /// screen can be reached by zooming in and dragging.
  final PhotoFit fit;

  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onOpenSettings;
  final VoidCallback onLongPress;

  /// Called when the photo leaves its normal size.
  final VoidCallback onZoomStart;

  /// Called when the photo is back at its normal size. May be called during
  /// build (if [photo] changes while zoomed), so it must not call setState.
  final VoidCallback onZoomEnd;

  final Duration idleTimeout;

  static const double maxScale = 4.0;
  static const double doubleTapScale = 2.5;

  /// Longest side of the sharper image that is loaded while zoomed. Keeps a
  /// 4:3 photo below 30 MB of memory, whatever its original resolution.
  static const int maxDetailSize = 3072;

  @override
  State<PhotoZoomLayer> createState() => _PhotoZoomLayerState();
}

class _PhotoZoomLayerState extends State<PhotoZoomLayer>
    with SingleTickerProviderStateMixin {
  /// Below this scale a finished pinch snaps back to the normal size.
  static const double _snapBackScale = 1.05;

  /// Below this scale the normal slide image is sharp enough.
  static const double _detailScale = 1.2;

  late final AnimationController _animation;

  // A point p of the photo (relative to the screen center) is shown at
  // p * _scale + _offset.
  bool _isZoomed = false;
  double _scale = 1.0;
  Offset _offset = Offset.zero;

  Tween<double> _scaleTween = Tween(begin: 1.0, end: 1.0);
  Tween<Offset> _offsetTween = Tween(begin: Offset.zero, end: Offset.zero);

  Size _viewport = Size.zero;

  // Current gesture
  int _pointerCount = 0;
  bool _multiTouch = false;
  bool _ignoreGesture = false;
  double _lastGestureScale = 1.0;
  Offset _lastFocalPoint = Offset.zero;
  Offset _doubleTapPosition = Offset.zero;

  Timer? _idleTimer;

  // Aspect ratio of the photo, needed to keep it on screen while dragging
  double? _aspectRatio;
  ImageStream? _imageStream;
  late final ImageStreamListener _imageListener = ImageStreamListener(
    (info, _) {
      final aspectRatio = info.image.width / info.image.height;
      info.dispose();
      if (_aspectRatio == aspectRatio) return;
      // Called right away if the photo is in memory, which is before the
      // zoomed photo is built. Otherwise it has to be laid out again.
      _aspectRatio = aspectRatio;
      if (_isZoomed && _imageStream != null) setState(() {});
    },
    onError: (_, _) {}, // Falls back to the full screen
  );

  ImageProvider? _detailImage;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    )..addListener(_onAnimationTick);
  }

  @override
  void didUpdateWidget(PhotoZoomLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photo.file.path != widget.photo.file.path) {
      // Fingers still on the screen must not zoom the new photo
      _ignoreGesture = _pointerCount > 0;
      _endZoom();
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    _releaseImages();
    _animation.dispose();
    super.dispose();
  }

  // --- Zoom state ---

  void _startZoom() {
    if (_isZoomed) return;
    _isZoomed = true;
    _imageStream = PhotoSlide.createOptimizedProvider(
      widget.photo.file,
      widget.screenSize,
    ).resolve(ImageConfiguration.empty)
      ..addListener(_imageListener);
    widget.onZoomStart();
  }

  /// Resets to the normal size immediately. Callers trigger the rebuild.
  void _endZoom() {
    if (!_isZoomed) return;
    _animation.stop();
    _idleTimer?.cancel();
    _isZoomed = false;
    _scale = 1.0;
    _offset = Offset.zero;
    _releaseImages();
    widget.onZoomEnd();
  }

  void _releaseImages() {
    _imageStream?.removeListener(_imageListener);
    _imageStream = null;
    _aspectRatio = null;
    // Do not keep the large image in the image cache
    _detailImage?.evict();
    _detailImage = null;
  }

  void _loadDetailImage() {
    if (_detailImage != null || _scale < _detailScale) return;
    final longestSide = widget.screenSize.longestSide;
    final size = math.min(
      (longestSide * PhotoZoomLayer.doubleTapScale).toInt(),
      PhotoZoomLayer.maxDetailSize,
    );
    if (size <= longestSide * 1.2) return; // Slide image is as good already
    setState(() {
      _detailImage = PhotoSlide.createProvider(widget.photo.file, size);
    });
  }

  /// Size of the whole photo at its normal scale, including the parts outside
  /// the screen if it fills the screen.
  Size get _photoSize {
    final aspectRatio = _aspectRatio;
    if (aspectRatio == null || _viewport.isEmpty) return _viewport;
    final isWiderThanScreen = aspectRatio > _viewport.aspectRatio;
    final fitsWidth = isWiderThanScreen == (widget.fit == PhotoFit.whole);
    return fitsWidth
        ? Size(_viewport.width, _viewport.width / aspectRatio)
        : Size(_viewport.height * aspectRatio, _viewport.height);
  }

  /// Keeps the photo on screen: no empty border where it is larger than the
  /// screen, centered where it is smaller.
  Offset _clampOffset(Offset offset, double scale) {
    final photoSize = _photoSize;
    final maxX = math.max(0.0, (photoSize.width * scale - _viewport.width) / 2);
    final maxY =
        math.max(0.0, (photoSize.height * scale - _viewport.height) / 2);
    return Offset(
      offset.dx.clamp(-maxX, maxX),
      offset.dy.clamp(-maxY, maxY),
    );
  }

  void _animateTo(double scale, Offset offset, {VoidCallback? onDone}) {
    _scaleTween = Tween(begin: _scale, end: scale);
    _offsetTween = Tween(begin: _offset, end: offset);
    // The future only completes if the animation is not interrupted
    _animation.forward(from: 0.0).then((_) {
      if (mounted) onDone?.call();
    });
  }

  void _onAnimationTick() {
    final t = Curves.easeOutCubic.transform(_animation.value);
    setState(() {
      _scale = _scaleTween.transform(t);
      _offset = _offsetTween.transform(t);
    });
  }

  void _zoomIn(Offset position) {
    _startZoom();
    _restartIdleTimer();
    const scale = PhotoZoomLayer.doubleTapScale;
    // Keep the tapped point under the finger
    final fromCenter = position - _viewport.center(Offset.zero);
    _animateTo(
      scale,
      _clampOffset(fromCenter * (1 - scale), scale),
      onDone: _loadDetailImage,
    );
  }

  void _zoomOut() {
    if (!_isZoomed) return;
    _animateTo(1.0, Offset.zero, onDone: () => setState(_endZoom));
  }

  // --- Touch handling ---

  void _onPointerDown(PointerDownEvent event) {
    if (_pointerCount == 0) {
      _multiTouch = false;
      _ignoreGesture = false;
    }
    _pointerCount++;
    if (_pointerCount > 1) _multiTouch = true;
    if (_pointerCount == 2) setState(() {}); // Turns off the long press
    _idleTimer?.cancel();
  }

  void _onPointerUp(PointerEvent event) {
    _pointerCount = math.max(0, _pointerCount - 1);
    if (_pointerCount == 1) setState(() {});
    if (_pointerCount == 0 && _isZoomed) _restartIdleTimer();
  }

  void _restartIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(widget.idleTimeout, _zoomOut);
  }

  void _onTap(VoidCallback action) {
    if (_isZoomed) {
      _zoomOut();
    } else if (!_multiTouch) {
      action();
    }
  }

  void _onDoubleTap() {
    if (_isZoomed) {
      _zoomOut();
    } else {
      _zoomIn(_doubleTapPosition);
    }
  }

  void _onScaleStart(ScaleStartDetails details) {
    _animation.stop();
    _lastGestureScale = 1.0;
    _lastFocalPoint = details.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_ignoreGesture) return;
    if (!_isZoomed) {
      // A single finger is a swipe, and pinching in does nothing at this size
      if (details.pointerCount < 2 || details.scale <= 1.0) return;
      if (widget.photo.isVideo) return;
      _startZoom();
    }
    final center = _viewport.center(Offset.zero);
    final newScale = (_scale * details.scale / _lastGestureScale)
        .clamp(1.0, PhotoZoomLayer.maxScale);
    // Keep the point between the fingers between the fingers
    final photoPoint = (_lastFocalPoint - center - _offset) / _scale;
    final newOffset = details.localFocalPoint - center - photoPoint * newScale;
    setState(() {
      _scale = newScale;
      _offset = _clampOffset(newOffset, newScale);
    });
    _lastGestureScale = details.scale;
    _lastFocalPoint = details.localFocalPoint;
  }

  void _onScaleEnd(ScaleEndDetails details) {
    if (_ignoreGesture) return;
    if (_isZoomed) {
      if (_scale < _snapBackScale) {
        _zoomOut();
      } else {
        _loadDetailImage();
      }
      return;
    }
    if (_multiTouch) return;
    // Zero unless the finger was still moving when lifted
    final velocity = details.velocity.pixelsPerSecond;
    if (velocity.dx.abs() <= velocity.dy.abs()) return;
    if (velocity.dx < 0) {
      widget.onNext();
    } else {
      widget.onPrevious();
    }
  }

  // --- UI ---

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (_viewport != constraints.biggest) {
          _viewport = constraints.biggest;
          _offset = _clampOffset(_offset, _scale); // e.g. screen rotated
        }
        return Listener(
          onPointerDown: _onPointerDown,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerUp,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _onScaleStart,
            onScaleUpdate: _onScaleUpdate,
            onScaleEnd: _onScaleEnd,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_isZoomed) _buildZoomedPhoto(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // No double tap at the edges (unless zoomed): it would
                    // delay every tap, and tapping twice skips two photos
                    _buildTapZone(1, widget.onPrevious, doubleTap: _isZoomed),
                    _buildTapZone(2, widget.onOpenSettings,
                        doubleTap: !widget.photo.isVideo),
                    _buildTapZone(1, widget.onNext, doubleTap: _isZoomed),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTapZone(int flex, VoidCallback onTap, {required bool doubleTap}) {
    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onTap(onTap),
        // Off with two fingers down, or holding them still before a pinch
        // would count as a long press
        onLongPress: _isZoomed || _pointerCount > 1 ? null : widget.onLongPress,
        onDoubleTapDown: doubleTap
            ? (details) {
                final box = context.findRenderObject()! as RenderBox;
                _doubleTapPosition = box.globalToLocal(details.globalPosition);
              }
            : null,
        onDoubleTap: doubleTap ? _onDoubleTap : null,
      ),
    );
  }

  Widget _buildZoomedPhoto() {
    final detailImage = _detailImage;
    final photoSize = _photoSize;
    return ClipRect(
      child: ColoredBox(
        color: Colors.black,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
            ..scaleByDouble(_scale, _scale, 1, 1),
          child: OverflowBox(
            minWidth: photoSize.width,
            maxWidth: photoSize.width,
            minHeight: photoSize.height,
            maxHeight: photoSize.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image(
                  image: PhotoSlide.createOptimizedProvider(
                    widget.photo.file,
                    widget.screenSize,
                  ),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                ),
                // Appears on top as soon as it is decoded
                if (detailImage != null)
                  Image(
                    image: detailImage,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
