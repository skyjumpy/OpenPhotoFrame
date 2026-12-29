import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../domain/interfaces/config_provider.dart';
import '../../domain/models/photo_entry.dart';
import '../../domain/models/photo_fit.dart';
import '../../domain/models/photo_pair.dart';
import 'photo_slide.dart';

/// Touch layer of the slideshow, including zoom.
///
/// Not zoomed: tap left/right edge or swipe to navigate, tap the center to
/// open the settings, pinch anywhere or double tap the center to zoom in,
/// long press anywhere for the actions of the photo.
///
/// Videos can't be zoomed.
///
/// Not zoomed, and the photo is too high for its area: swipe up or down to move
/// it. This also works for videos.
///
/// Zoomed: drag to move around, pinch to change the zoom, tap to zoom out.
/// After [idleTimeout] without a touch the photo zooms out by itself, so an
/// unattended frame always returns to the slideshow.
///
/// With a [partner] on the right half of the screen, zoom and long press act on
/// the photo that was touched.
///
/// Invisible until zoomed. While zoomed it draws the photo on black above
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
    this.partner,
    this.isHalf = false,
    this.partnerFit = PhotoFit.whole,
    this.position = 0,
    this.partnerPosition = 0,
    this.onMoveStart,
    this.onMove,
    this.onMoveEnd,
    this.idleTimeout = const Duration(minutes: 1),
  });

  final PhotoEntry photo;

  /// The size a photo is decoded for in physical pixels, as used for the
  /// slides: the screen, or its half if there is a [partner].
  final Size screenSize;

  /// How the slide shows [photo]. The cropped parts of a photo that fills the
  /// screen can be reached by zooming in and dragging.
  final PhotoFit fit;

  /// Shown on the right half of the screen, while [photo] is on the left one.
  final PhotoEntry? partner;
  final PhotoFit partnerFit;

  /// True if there is no [partner], but [photo] is as wide as if there was one,
  /// in the middle of the screen.
  final bool isHalf;

  /// Which part of a photo that is too high is visible, see
  /// [ConfigProvider.getPhotoPosition].
  final double position;
  final double partnerPosition;

  /// Called when a finger starts to move a photo up or down.
  final VoidCallback? onMoveStart;

  /// Called with the new position of the photo while it is moved.
  final void Function(PhotoEntry photo, double position)? onMove;

  /// Called when the finger is lifted. Like [onZoomEnd] it may be called during
  /// build.
  final VoidCallback? onMoveEnd;

  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onOpenSettings;

  /// Called with the photo under the finger.
  final ValueChanged<PhotoEntry> onLongPress;

  /// Called when the photo leaves its normal size.
  final VoidCallback onZoomStart;

  /// Called when the photo is back at its normal size. May be called during
  /// build (if the photos change while zoomed), so it must not call setState.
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

  // A point p of the photo (relative to its center) is shown at
  // p * _scale + _offset (relative to the screen center).
  bool _isZoomed = false;
  double _scale = 1.0;
  Offset _offset = Offset.zero;

  Tween<double> _scaleTween = Tween(begin: 1.0, end: 1.0);
  Tween<Offset> _offsetTween = Tween(begin: Offset.zero, end: Offset.zero);

  Size _viewport = Size.zero;

  // Which photo of a pair is zoomed
  bool _isPartnerZoomed = false;

  // Current gesture
  int _pointerCount = 0;
  bool _multiTouch = false;
  bool _ignoreGesture = false;
  double _lastGestureScale = 1.0;
  Offset _lastFocalPoint = Offset.zero;
  Offset _doubleTapPosition = Offset.zero;
  Offset _downPosition = Offset.zero;

  // The photo that is being moved up or down, with its position. Kept here,
  // because several moves can come before the next build.
  PhotoEntry? _movedPhoto;
  double _movedPosition = 0;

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
    if (oldWidget.photo.file.path != widget.photo.file.path ||
        oldWidget.partner?.file.path != widget.partner?.file.path) {
      // Fingers still on the screen must not zoom the new photo
      _ignoreGesture = _pointerCount > 0;
      _endMove();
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

  /// The photo that is zoomed.
  PhotoEntry get _photo => _isPartnerZoomed ? widget.partner! : widget.photo;

  PhotoFit get _fit => _isPartnerZoomed ? widget.partnerFit : widget.fit;

  double _positionOf(PhotoEntry photo) => identical(photo, widget.partner)
      ? widget.partnerPosition
      : widget.position;

  /// By how much [photo] can be moved up and down at its normal size.
  double _hiddenHeight(PhotoEntry photo) => hiddenPhotoHeight(
    aspectRatio: photo.aspectRatio,
    area: _cell,
    fit: identical(photo, widget.partner) ? widget.partnerFit : widget.fit,
  );

  bool _isOnPartner(Offset position) =>
      widget.partner != null && position.dx > _viewport.width / 2;

  double get _pairGap => photoPairGap / MediaQuery.devicePixelRatioOf(context);

  /// The part of the screen the photo has at its normal size.
  Size get _cell => widget.partner == null && !widget.isHalf
      ? _viewport
      : Size((_viewport.width - _pairGap) / 2, _viewport.height);

  /// Where the photo is at its normal size, relative to the screen center.
  Offset get _homeOffset {
    final dy = -_positionOf(_photo) * _hiddenHeight(_photo) / 2;
    if (widget.partner == null) return Offset(0, dy);
    final distance = (_viewport.width + _pairGap) / 4;
    return Offset(_isPartnerZoomed ? distance : -distance, dy);
  }

  /// Starts to zoom the photo at [position].
  void _startZoom(Offset position) {
    if (_isZoomed) return;
    _isZoomed = true;
    _isPartnerZoomed = _isOnPartner(position);
    _offset = _homeOffset;
    _imageStream = PhotoSlide.createOptimizedProvider(
      _photo.file,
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
    _isPartnerZoomed = false;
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
      _detailImage = PhotoSlide.createProvider(_photo.file, size);
    });
  }

  /// Size of the whole photo at its normal scale, including the cropped parts
  /// if it fills the screen or its half.
  Size get _photoSize {
    final aspectRatio = _aspectRatio ?? _photo.aspectRatio;
    final cell = _cell;
    if (aspectRatio == null || cell.isEmpty) return cell;
    final isWiderThanCell = aspectRatio > cell.aspectRatio;
    final fitsWidth = isWiderThanCell == (_fit == PhotoFit.whole);
    return fitsWidth
        ? Size(cell.width, cell.width / aspectRatio)
        : Size(cell.height * aspectRatio, cell.height);
  }

  /// Keeps the photo on screen: no empty border where it is larger than the
  /// screen, centered where it is smaller. The photos of a pair start beside
  /// the center, so they only move there as they grow.
  Offset _clampOffset(Offset offset, double scale) {
    final photoSize = _photoSize;
    final spareX = (photoSize.width * scale - _viewport.width) / 2;
    final maxX =
        widget.partner == null ? math.max(0.0, spareX) : spareX.abs();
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
    _startZoom(position);
    _restartIdleTimer();
    const scale = PhotoZoomLayer.doubleTapScale;
    // Keep the tapped point under the finger
    final home = _homeOffset;
    final fromCenter = position - _viewport.center(Offset.zero) - home;
    _animateTo(
      scale,
      _clampOffset(home + fromCenter * (1 - scale), scale),
      onDone: _loadDetailImage,
    );
  }

  void _zoomOut() {
    if (!_isZoomed) return;
    _animateTo(1.0, _homeOffset, onDone: () => setState(_endZoom));
  }

  // --- Touch handling ---

  void _onPointerDown(PointerDownEvent event) {
    if (_pointerCount == 0) {
      _multiTouch = false;
      _downPosition = event.localPosition;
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
    _startMove(details.localFocalPoint);
  }

  /// Starts to move the photo if the finger, now at [position], went more up or
  /// down than sideways.
  void _startMove(Offset position) {
    if (_isZoomed || _multiTouch || _ignoreGesture || widget.onMove == null) {
      return;
    }
    final way = position - _downPosition;
    if (way.dy.abs() <= way.dx.abs()) return;
    final photo = _isOnPartner(_downPosition) ? widget.partner! : widget.photo;
    if (_hiddenHeight(photo) == 0) return;
    _movedPhoto = photo;
    _movedPosition = _positionOf(photo);
    widget.onMoveStart?.call();
  }

  void _move(double distance) {
    final photo = _movedPhoto!;
    final hiddenHeight = _hiddenHeight(photo);
    if (hiddenHeight == 0) return; // The screen was turned
    _movedPosition =
        (_movedPosition - 2 * distance / hiddenHeight).clamp(-1.0, 1.0);
    widget.onMove!(photo, _movedPosition);
  }

  /// Returns false if no photo was being moved.
  bool _endMove() {
    if (_movedPhoto == null) return false;
    _movedPhoto = null;
    widget.onMoveEnd?.call();
    return true;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_ignoreGesture) return;
    if (_movedPhoto != null) {
      _move(details.localFocalPoint.dy - _lastFocalPoint.dy);
      _lastFocalPoint = details.localFocalPoint;
      return;
    }
    if (!_isZoomed) {
      // A single finger is a swipe, and pinching in does nothing at this size
      if (details.pointerCount < 2 || details.scale <= 1.0) return;
      if (widget.photo.isVideo) return;
      _startZoom(details.localFocalPoint);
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
    if (_endMove()) return;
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

  Offset _toLocal(Offset globalPosition) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(globalPosition);

  Widget _buildTapZone(int flex, VoidCallback onTap, {required bool doubleTap}) {
    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onTap(onTap),
        // Off with two fingers down, or holding them still before a pinch
        // would count as a long press
        onLongPressStart: _isZoomed || _pointerCount > 1
            ? null
            : (details) {
                final position = _toLocal(details.globalPosition);
                widget.onLongPress(
                  _isOnPartner(position) ? widget.partner! : widget.photo,
                );
              },
        onDoubleTapDown: doubleTap
            ? (details) =>
                  _doubleTapPosition = _toLocal(details.globalPosition)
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
                    _photo.file,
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
