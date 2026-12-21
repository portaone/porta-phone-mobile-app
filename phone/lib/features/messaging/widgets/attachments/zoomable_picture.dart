import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// The geometry of a picture zoomed inside its page, as pure functions.
///
/// The picture is drawn as `offset + scale * point`: [scale] 1 and offset
/// zero is the page at rest, the picture fitted whole and centred in it.
abstract final class PictureZoom {
  /// The most a picture is enlarged.
  static const maxScale = 5.0;

  /// The scale a double tap zooms to.
  static const doubleTapScale = 2.5;

  /// How small the fingers may make a picture before it springs back to 1x
  /// on release: a pinch under 1x is felt, not refused.
  static const minPinchScale = 0.6;

  /// The scale above which the picture counts as zoomed: the page then pans
  /// and keeps the pager still.
  static const zoomedAbove = 1.01;

  /// A drag down this part of the page's height closes the viewer.
  static const dismissPart = 0.15;

  /// A fling down this fast closes the viewer, whatever the distance.
  static const dismissVelocity = 700.0;

  /// Where a picture of [picture] size lies in a page of [page] size at rest:
  /// fitted whole and centred, as [BoxFit.contain] draws it. The whole page
  /// while the picture's size is not known.
  static Rect pictureRect(Size page, Size? picture) {
    final full = Offset.zero & page;
    if (picture == null || picture.isEmpty || page.isEmpty) return full;
    final fitted = applyBoxFit(BoxFit.contain, picture, page).destination;
    return Alignment.center.inscribe(fitted, full);
  }

  /// The offset that keeps the point under [focal] where it is when the
  /// scale goes from [from] to [to].
  static Offset scaledAbout({
    required Offset offset,
    required double from,
    required double to,
    required Offset focal,
  }) => focal - (focal - offset) * (to / from);

  /// [offset] held so that [picture], drawn at [scale], covers as much of
  /// [page] as it can: an edge of a picture larger than the page never comes
  /// inside it, a picture smaller than the page along an axis is centred
  /// along it. The black bars of [BoxFit.contain] are not the picture: they
  /// are never panned into.
  static Offset clampOffset({
    required Offset offset,
    required double scale,
    required Size page,
    required Rect picture,
  }) => Offset(
    _clampAxis(offset.dx, scale, page.width, picture.left, picture.right),
    _clampAxis(offset.dy, scale, page.height, picture.top, picture.bottom),
  );

  static double _clampAxis(double offset, double scale, double extent, double start, double end) {
    final size = (end - start) * scale;
    if (size <= extent) return (extent - size) / 2 - start * scale;
    return offset.clamp(extent - end * scale, -start * scale);
  }

  /// Where a double tap at [tap] takes the picture: back to rest when it is
  /// zoomed, else to [doubleTapScale] with the tapped point kept under the
  /// finger as far as the edges allow.
  static ({double scale, Offset offset}) doubleTapTarget({
    required double scale,
    required Offset offset,
    required Offset tap,
    required Size page,
    required Rect picture,
  }) {
    if (scale > zoomedAbove) return (scale: 1.0, offset: Offset.zero);
    final zoomed = scaledAbout(offset: offset, from: scale, to: doubleTapScale, focal: tap);
    return (
      scale: doubleTapScale,
      offset: clampOffset(offset: zoomed, scale: doubleTapScale, page: page, picture: picture),
    );
  }

  /// Whether a drag to close that moved the page by [drag] and was let go at
  /// [velocity] closes the viewer: far enough down, or flung down. A fling
  /// up keeps it open whatever the distance.
  static bool shouldDismiss({required Offset drag, required Offset velocity, required Size page}) {
    if (velocity.dy < -dismissVelocity) return false;
    return drag.dy > page.height * dismissPart || velocity.dy > dismissVelocity;
  }

  /// How opaque the black page stays while it is dragged by [drag]: clear at
  /// half the page's height.
  static double dismissOpacity(Offset drag, Size page) {
    if (page.height <= 0) return 1;
    return 1 - (drag.dy.abs() / (page.height / 2)).clamp(0.0, 1.0);
  }
}

/// A picture of the viewer that zooms and pans the way a phone's gallery does.
///
/// - Two fingers zoom about their middle from 1x to [PictureZoom.maxScale],
///   the picture following the fingers; let go under 1x, it springs back.
/// - A double tap zooms to [PictureZoom.doubleTapScale] at the tapped point,
///   or back to 1x.
/// - Zoomed, one finger pans, held within the picture's edges; a pan that goes
///   on past the left or right edge drives the enclosing [PageView] by hand,
///   so the next page follows the same finger, and the pager's own physics
///   settle it when the finger lifts.
/// - At 1x one finger is not the picture's: across, the pager turns the page;
///   down or up, the drag goes to [onDismissUpdate] and [onDismissEnd].
///
/// The picture is decoded at the size of the page in device pixels, not at
/// its own, and again at [PictureZoom.doubleTapScale] times that once it
/// stays zoomed in past 1.5x; the sharper copy is dropped when the zoom is
/// reset.
class ZoomablePicture extends StatefulWidget {
  const ZoomablePicture({
    required this.image,
    required this.active,
    this.semanticLabel,
    this.onZoomChanged,
    this.onDismissUpdate,
    this.onDismissEnd,
    super.key,
  });

  /// The picture at its own size; it is decoded smaller.
  final ImageProvider image;

  /// The page is the one the pager rests on; a page left behind goes back
  /// to 1x.
  final bool active;

  final String? semanticLabel;

  /// Fires when the picture becomes zoomed and when it comes back to rest.
  final ValueChanged<bool>? onZoomChanged;

  /// A move of a drag to close, at 1x.
  final ValueChanged<Offset>? onDismissUpdate;

  /// The end of a drag to close, with the speed it was let go at.
  final ValueChanged<Velocity>? onDismissEnd;

  @override
  State<ZoomablePicture> createState() => _ZoomablePictureState();
}

/// What the finger or fingers on the picture are doing.
enum _Mode { none, pinch, pan, dismiss }

/// The scale gesture of the picture, which takes the gesture at once when a
/// second finger comes down: a pinch moves each finger only a little, and the
/// pager's drag, which needs a short move of one finger, would win it first.
class _PinchGestureRecognizer extends ScaleGestureRecognizer {
  _PinchGestureRecognizer({super.debugOwner});

  final _down = <int>{};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _down.add(event.pointer);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerUpEvent || event is PointerCancelEvent) _down.remove(event.pointer);
    super.handleEvent(event);
    // Taken once the second finger's place is known: the pinch then starts
    // from the true middle of the two.
    if (event is PointerDownEvent && _down.length == 2) resolve(GestureDisposition.accepted);
  }

  @override
  void rejectGesture(int pointer) {
    _down.remove(pointer);
    super.rejectGesture(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _down.clear();
    super.didStopTrackingLastPointer(pointer);
  }
}

class _ZoomablePictureState extends State<ZoomablePicture> with SingleTickerProviderStateMixin {
  static const _sharpAbove = 1.5;

  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..addListener(_onAnimate);

  double _scale = 1;
  Offset _offset = Offset.zero;
  bool _reportedZoomed = false;

  double _fromScale = 1;
  double _toScale = 1;
  Offset _fromOffset = Offset.zero;
  Offset _toOffset = Offset.zero;

  _Mode _mode = _Mode.none;
  double _startScale = 1;
  Offset _startPoint = Offset.zero;
  Offset? _doubleTapAt;

  /// The drag of the pager while a pan goes on past an edge, and how far the
  /// finger has moved it, in the finger's direction.
  Drag? _pagerDrag;
  double _handed = 0;

  Size _page = Size.zero;
  Size? _pictureSize;
  bool _sharp = false;
  ImageProvider? _sharpImage;

  ImageProvider? _watched;
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_onImage);
  bool _resolving = false;

  Rect get _picture => PictureZoom.pictureRect(_page, _pictureSize);

  bool get _zoomed => _scale > PictureZoom.zoomedAbove;

  @override
  void didUpdateWidget(ZoomablePicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Silent: the viewer forgets the zoom of a page it has left by itself,
    // and it is building now.
    if (oldWidget.active && !widget.active) _reset();
  }

  @override
  void dispose() {
    _pagerDrag?.cancel();
    _stream?.removeListener(_listener);
    _forgetSharp();
    _animation.dispose();
    super.dispose();
  }

  void _reset() {
    _animation.stop();
    _endPagerDrag(0);
    _mode = _Mode.none;
    _scale = 1;
    _offset = Offset.zero;
    _reportedZoomed = false;
    _forgetSharp();
  }

  void _forgetSharp() {
    if (!_sharp) return;
    _sharp = false;
    unawaited(_sharpImage?.evict());
  }

  /// Follows the size of the decoded picture: its proportions place it in the
  /// page.
  void _watch(ImageProvider image) {
    if (image == _watched) return;
    _watched = image;
    _stream?.removeListener(_listener);
    _resolving = true;
    _stream = image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
    _resolving = false;
  }

  void _onImage(ImageInfo info, bool _) {
    final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
    if (size == _pictureSize) return;
    // A picture in the cache already answers while the page is being built.
    if (_resolving || !mounted) {
      _pictureSize = size;
    } else {
      setState(() => _pictureSize = size);
    }
  }

  void _set(double scale, Offset offset) {
    setState(() {
      _scale = scale;
      _offset = offset;
    });
    final zoomed = _zoomed;
    if (zoomed != _reportedZoomed) {
      _reportedZoomed = zoomed;
      widget.onZoomChanged?.call(zoomed);
    }
  }

  void _animateTo(double scale, Offset offset) {
    _fromScale = _scale;
    _fromOffset = _offset;
    _toScale = scale;
    _toOffset = offset;
    unawaited(_animation.forward(from: 0).whenComplete(_settled));
  }

  void _onAnimate() {
    final t = Curves.easeOutCubic.transform(_animation.value);
    _set(_fromScale + (_toScale - _fromScale) * t, Offset.lerp(_fromOffset, _toOffset, t)!);
  }

  /// A zoom that stays: sharper pixels when it is deep enough.
  void _settled() {
    if (!mounted || _animation.isAnimating) return;
    if (_scale > _sharpAbove && !_sharp) setState(() => _sharp = true);
  }

  void _onStart(ScaleStartDetails details) {
    _animation.stop();
    if (details.pointerCount > 1) {
      _mode = _Mode.pinch;
      _startScale = _scale;
      _startPoint = (details.localFocalPoint - _offset) / _scale;
    } else if ((_scale - 1).abs() > PictureZoom.zoomedAbove - 1) {
      _mode = _Mode.pan;
    } else {
      _mode = _Mode.dismiss;
    }
  }

  void _onUpdate(ScaleUpdateDetails details) {
    switch (_mode) {
      case _Mode.pinch:
        final scale = (_startScale * details.scale).clamp(PictureZoom.minPinchScale, PictureZoom.maxScale);
        final offset = details.localFocalPoint - _startPoint * scale;
        _set(scale, PictureZoom.clampOffset(offset: offset, scale: scale, page: _page, picture: _picture));
      case _Mode.pan:
        _pan(details.focalPointDelta, details.focalPoint);
      case _Mode.dismiss:
        widget.onDismissUpdate?.call(details.focalPointDelta);
      case _Mode.none:
        break;
    }
  }

  void _onEnd(ScaleEndDetails details) {
    final mode = _mode;
    _mode = _Mode.none;
    switch (mode) {
      case _Mode.pinch:
      case _Mode.pan:
        _endPagerDrag(details.velocity.pixelsPerSecond.dx);
        if (_scale < 1) {
          _animateTo(1, Offset.zero);
        } else {
          _settled();
        }
      case _Mode.dismiss:
        widget.onDismissEnd?.call(details.velocity);
      case _Mode.none:
        break;
    }
  }

  /// One finger on a zoomed picture. Across, the finger first takes back what
  /// it gave the pager, then pans the picture, and what the picture's edge
  /// stops goes on to the pager.
  void _pan(Offset delta, Offset globalPosition) {
    var dx = delta.dx;
    if (_handed != 0) {
      final next = _handed + dx;
      if (next == 0 || next.sign == _handed.sign) {
        _handed += _toPager(dx, globalPosition);
        dx = 0;
      } else {
        _handed += _toPager(-_handed, globalPosition);
        dx = next;
      }
    }
    final wanted = _offset + Offset(dx, delta.dy);
    final held = PictureZoom.clampOffset(offset: wanted, scale: _scale, page: _page, picture: _picture);
    _set(_scale, held);
    final rest = wanted.dx - held.dx;
    if (rest != 0) _handed += _toPager(rest, globalPosition);
  }

  /// Moves the enclosing pager by [dx] of the finger, within its first and
  /// last page; answers how much it moved.
  double _toPager(double dx, Offset globalPosition) {
    final position = Scrollable.maybeOf(context, axis: Axis.horizontal)?.position;
    if (position == null || !position.hasPixels || !position.hasContentDimensions) return 0;
    final sign = axisDirectionIsReversed(position.axisDirection) ? -1.0 : 1.0;
    final target = (position.pixels - sign * dx).clamp(position.minScrollExtent, position.maxScrollExtent);
    final given = (position.pixels - target) * sign;
    if (given == 0) return 0;
    _pagerDrag ??= position.drag(DragStartDetails(globalPosition: globalPosition), () => _pagerDrag = null);
    _pagerDrag?.update(DragUpdateDetails(globalPosition: globalPosition, delta: Offset(given, 0), primaryDelta: given));
    return given;
  }

  /// Lets the pager settle by its own physics: on the page it is nearer to,
  /// or the one [velocity] flings it to while the finger was moving it.
  void _endPagerDrag(double velocity) {
    final drag = _pagerDrag;
    final handed = _handed;
    _pagerDrag = null;
    _handed = 0;
    if (drag == null) return;
    final speed = handed == 0 ? 0.0 : velocity;
    drag.end(
      DragEndDetails(
        velocity: Velocity(pixelsPerSecond: Offset(speed, 0)),
        primaryVelocity: speed,
      ),
    );
  }

  void _onDoubleTapDown(TapDownDetails details) => _doubleTapAt = details.localPosition;

  void _onDoubleTap() {
    final target = PictureZoom.doubleTapTarget(
      scale: _scale,
      offset: _offset,
      tap: _doubleTapAt ?? _page.center(Offset.zero),
      page: _page,
      picture: _picture,
    );
    _animateTo(target.scale, target.offset);
  }

  ImageProvider _decoded(Size page, double pixelRatio, double times) => ResizeImage(
    widget.image,
    width: (page.width * pixelRatio * times).round(),
    height: (page.height * pixelRatio * times).round(),
    policy: ResizeImagePolicy.fit,
    allowUpscaling: false,
  );

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final page = constraints.biggest;
        _page = page;
        final screen = _decoded(page, pixelRatio, 1);
        _watch(screen);
        _sharpImage = _decoded(page, pixelRatio, PictureZoom.doubleTapScale);

        return RawGestureDetector(
          // The black bars beside the picture take a pinch and a double tap too.
          behavior: HitTestBehavior.opaque,
          // Zoom is for the eye; the picture's node keeps its name.
          excludeFromSemantics: true,
          gestures: {
            _PinchGestureRecognizer: GestureRecognizerFactoryWithHandlers<_PinchGestureRecognizer>(
              () => _PinchGestureRecognizer(debugOwner: this),
              (recognizer) => recognizer
                ..onStart = _onStart
                ..onUpdate = _onUpdate
                ..onEnd = _onEnd,
            ),
            DoubleTapGestureRecognizer: GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
              () => DoubleTapGestureRecognizer(debugOwner: this),
              (recognizer) => recognizer
                ..onDoubleTapDown = _onDoubleTapDown
                ..onDoubleTap = _onDoubleTap,
            ),
          },
          // A zoomed picture does not spill over the neighbour sliding in.
          child: ClipRect(
            child: Transform.translate(
              offset: _offset,
              child: Transform.scale(
                scale: _scale,
                alignment: Alignment.topLeft,
                child: Image(
                  image: _sharp ? _sharpImage! : screen,
                  width: page.width,
                  height: page.height,
                  fit: BoxFit.contain,
                  // The screen copy stays until the sharper one is in.
                  gaplessPlayback: true,
                  semanticLabel: widget.semanticLabel,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
