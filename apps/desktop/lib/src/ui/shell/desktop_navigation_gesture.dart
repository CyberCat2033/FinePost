import 'dart:async';

import 'package:finepost_design_system/finepost_design_system.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class DesktopNavigationGesture extends StatefulWidget {
  const DesktopNavigationGesture({
    super.key,
    required this.onBack,
    required this.canGoBack,
    required this.onForward,
    required this.canGoForward,
    this.shouldIgnoreGesture,
    this.gestureScope,
    required this.child,
  });

  final VoidCallback onBack;
  final bool Function() canGoBack;
  final VoidCallback onForward;
  final bool Function() canGoForward;
  final bool Function()? shouldIgnoreGesture;
  final Object? Function()? gestureScope;
  final Widget child;

  @override
  State<DesktopNavigationGesture> createState() =>
      _DesktopNavigationGestureState();
}

enum _Direction { none, back, forward }

enum _ActiveInput { none, panZoom, scroll }

class _DesktopNavigationGestureState extends State<DesktopNavigationGesture> {
  static const _burstGap = Duration(milliseconds: 180);
  _ActiveInput _activeInput = _ActiveInput.none;
  int? _activePanPointer;
  Object? _startScope;
  Offset _travel = Offset.zero;
  _Direction _lockedDirection = _Direction.none;
  bool _ignored = false;
  Duration? _lastScrollStamp;
  Duration _lastEventStamp = Duration.zero;
  Duration? _committedStamp;
  Timer? _endTimer;
  _Direction _direction = _Direction.none;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointer);
  }

  @override
  void dispose() {
    _endTimer?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_handlePointer);
    super.dispose();
  }

  bool _isRenderAncestor(RenderObject ancestor, RenderObject child) {
    for (var parent = child.parent; parent != null; parent = parent.parent) {
      if (identical(parent, ancestor)) return true;
    }
    return false;
  }

  // SingleChildScrollView's private viewport exposes its axis via Scrollable.
  bool _isHorizontalAbstractViewport(RenderObject viewport) {
    bool? horizontal;
    void visit(Element element) {
      if (horizontal != null) return;
      if (element is RenderObjectElement) {
        final ro = element.renderObject;
        if (identical(ro, viewport)) {
          horizontal =
              element.findAncestorStateOfType<ScrollableState>()?.widget.axis ==
              Axis.horizontal;
          return;
        }
        if (!_isRenderAncestor(ro, viewport)) return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return horizontal ?? false;
  }

  bool _canNavigate() =>
      mounted &&
      ModalRoute.of(context)?.isCurrent != false &&
      !(widget.shouldIgnoreGesture?.call() ?? false);

  bool _ownsGesture(PointerEvent event) {
    if (!_canNavigate()) return false;
    final result = HitTestResult();
    GestureBinding.instance.hitTestInView(result, event.position, event.viewId);
    for (final entry in result.path) {
      final target = entry.target;
      if (target is RenderViewportBase) {
        if (target.axis == Axis.horizontal) return false;
      } else if (target is RenderAbstractViewport &&
          _isHorizontalAbstractViewport(target)) {
        return false;
      }
    }
    return true;
  }

  void _reset() {
    _endTimer?.cancel();
    _activeInput = _ActiveInput.none;
    _activePanPointer = null;
    _lastScrollStamp = null;
    _startScope = null;
    _travel = Offset.zero;
    _lockedDirection = _Direction.none;
    if (mounted) _showProgress(_Direction.none, 0);
  }

  void _start(PointerEvent event, _ActiveInput input) {
    _reset();
    _activeInput = input;
    _startScope = widget.gestureScope?.call();
    _ignored = !_ownsGesture(event);
  }

  void _handlePointer(PointerEvent event) {
    if (!mounted) return;
    if (!const {
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    }.contains(defaultTargetPlatform)) {
      return;
    }

    if (event is PointerPanZoomStartEvent) {
      _committedStamp = null;
      _start(event, _ActiveInput.panZoom);
      _activePanPointer = event.pointer;
    } else if (event is PointerPanZoomUpdateEvent) {
      if (_activeInput != _ActiveInput.panZoom ||
          event.pointer != _activePanPointer ||
          _ignored) {
        return;
      }
      _travel = event.pan;
      _update();
    } else if (event is PointerPanZoomEndEvent) {
      if (_activeInput != _ActiveInput.panZoom ||
          event.pointer != _activePanPointer) {
        return;
      }
      _finish(event.timeStamp);
    } else if (event is PointerScrollEvent) {
      if (_activeInput == _ActiveInput.panZoom) return;
      final stamp = event.timeStamp;
      final committed = _committedStamp;
      if (committed != null &&
          stamp >= committed &&
          stamp - committed < const Duration(milliseconds: 550)) {
        return;
      }
      final last = _lastScrollStamp;
      if (_activeInput != _ActiveInput.scroll ||
          last == null ||
          stamp < last ||
          stamp - last > _burstGap) {
        _start(event, _ActiveInput.scroll);
      }
      _lastScrollStamp = stamp;
      _lastEventStamp = stamp;
      _endTimer?.cancel();
      _endTimer = Timer(_burstGap, () => _finish(_lastEventStamp + _burstGap));
      if (_ignored) return;
      // Natural scrolling reports the opposite of finger travel.
      _travel -= event.scrollDelta;
      _update();
    }
  }

  bool _isHorizontallyDominant(Offset travel) =>
      travel.dx.abs() > travel.dy.abs() * 2;

  bool _canGo(_Direction direction) => switch (direction) {
    _Direction.back => widget.canGoBack(),
    _Direction.forward => widget.canGoForward(),
    _Direction.none => false,
  };

  void _update() {
    if (_travel.distance <= 16 || !_isHorizontallyDominant(_travel)) {
      _showProgress(_Direction.none, 0);
      return;
    }
    final direction = _travel.dx < 0 ? _Direction.back : _Direction.forward;
    if (_lockedDirection == _Direction.none) _lockedDirection = direction;
    if (direction != _lockedDirection || !_canGo(direction)) {
      _showProgress(_Direction.none, 0);
      return;
    }
    _showProgress(direction, (_travel.dx.abs() / 120).clamp(0.0, 1.0));
  }

  void _showProgress(_Direction direction, double progress) {
    if (_direction == direction && _progress == progress) return;
    setState(() {
      _direction = direction;
      _progress = progress;
    });
  }

  void _finish(Duration stamp) {
    if (!_ignored &&
        _progress >= 1 &&
        _canNavigate() &&
        widget.gestureScope?.call() == _startScope &&
        _isHorizontallyDominant(_travel) &&
        _canGo(_direction)) {
      _committedStamp = stamp;
      if (_direction == _Direction.back) {
        widget.onBack();
      } else {
        widget.onForward();
      }
    }
    _reset();
  }

  Widget _indicator(_Direction direction) {
    final back = direction == _Direction.back;
    final progress = _direction == direction ? _progress : 0.0;
    final ready = progress >= 1;
    final scheme = Theme.of(context).colorScheme;
    final duration = AppMotion.duration(context, AppMotion.fast);
    final offset = progress > 0 ? 0.25 : -1.1;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Align(
          alignment: back ? Alignment.centerLeft : Alignment.centerRight,
          child: AnimatedSlide(
            key: back
                ? const Key('nav_gesture_back_indicator')
                : const Key('nav_gesture_forward_indicator'),
            offset: Offset(back ? offset : -offset, 0),
            duration: duration,
            curve: AppMotion.standard,
            child: AnimatedOpacity(
              opacity: progress > 0 ? 1 : 0,
              duration: duration,
              curve: AppMotion.standard,
              child: Transform.scale(
                scale: 0.8 + progress * 0.2,
                child: Material(
                  elevation: 4,
                  shape: const CircleBorder(),
                  color: ready
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHigh,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      back
                          ? Icons.arrow_back_rounded
                          : Icons.arrow_forward_rounded,
                      color: ready
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        _indicator(_Direction.back),
        _indicator(_Direction.forward),
      ],
    );
  }
}
