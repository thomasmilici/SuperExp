import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:gamepads/gamepads.dart';

import 'aspetto/componenti.dart';

/// Tasti del controller usati dalle schermate, oltre a direzioni e A.
enum Pad { b, x, y, left, right, menu, quick }

class PadIntent extends Intent {
  const PadIntent(this.pad);
  final Pad pad;
}

/// Trasforma controller e tastiera negli stessi comandi, così ogni schermata si usa in entrambi i modi.
class Controller {
  Controller({Stream<NormalizedGamepadEvent>? events}) {
    _subscription = (events ?? Gamepads.normalizedEvents).listen(_onEvent);
  }

  static const _threshold = .6;
  static const _firstRepeat = Duration(milliseconds: 400);
  static const _nextRepeat = Duration(milliseconds: 110);

  /// Spento durante lo streaming: il controller serve al gioco, anche se il sistema lo fa leggere a tutti.
  bool enabled = true;

  late final StreamSubscription<NormalizedGamepadEvent> _subscription;
  final _held = <TraversalDirection>{};
  final _down = <GamepadButton>{};
  double _stickX = 0, _stickY = 0;
  TraversalDirection? _direction;
  Timer? _repeat;

  void dispose() {
    _repeat?.cancel();
    _subscription.cancel();
  }

  static bool get _inFront {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  static void send(Intent intent) {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context != null) Actions.maybeInvoke(context, intent);
  }

  void _onEvent(NormalizedGamepadEvent e) {
    if (!enabled || !_inFront) {
      _held.clear();
      _down.clear();
      _stickX = _stickY = 0;
      _move(null);
      return;
    }
    switch (e.axis) {
      case GamepadAxis.leftStickX: _stickX = e.value;
      case GamepadAxis.leftStickY: _stickY = e.value;
      case _:
    }
    final pressed = e.value > .5;
    final direction = switch (e.button) {
      GamepadButton.dpadUp => TraversalDirection.up,
      GamepadButton.dpadDown => TraversalDirection.down,
      GamepadButton.dpadLeft => TraversalDirection.left,
      GamepadButton.dpadRight => TraversalDirection.right,
      _ => null,
    };
    if (direction != null) pressed ? _held.add(direction) : _held.remove(direction);
    _move(_held.lastOrNull ?? _fromStick());

    if (e.button == null || direction != null) return;
    // Android ripete l'evento finché il tasto è giù: conta solo il primo.
    if (!pressed) _down.remove(e.button);
    if (!pressed || !_down.add(e.button!)) return;
    final intent = switch (e.button) {
      GamepadButton.a => const ActivateIntent(),
      GamepadButton.b => const PadIntent(Pad.b),
      GamepadButton.x => const PadIntent(Pad.x),
      GamepadButton.y => const PadIntent(Pad.y),
      GamepadButton.leftBumper => const PadIntent(Pad.left),
      GamepadButton.rightBumper => const PadIntent(Pad.right),
      GamepadButton.start => const PadIntent(Pad.menu),
      GamepadButton.back => const PadIntent(Pad.quick),
      _ => null,
    };
    if (intent != null) send(intent);
  }

  TraversalDirection? _fromStick() {
    if (_stickX.abs() < _threshold && _stickY.abs() < _threshold) return null;
    if (_stickX.abs() > _stickY.abs()) return _stickX > 0 ? TraversalDirection.right : TraversalDirection.left;
    return _stickY > 0 ? TraversalDirection.up : TraversalDirection.down;
  }

  void _move(TraversalDirection? direction) {
    if (direction == _direction) return;
    _direction = direction;
    _repeat?.cancel();
    if (direction == null) return;
    send(DirectionalFocusIntent(direction));
    _repeat = Timer(_firstRepeat, () {
      _repeat = Timer.periodic(_nextRepeat, (_) => enabled && _inFront ? send(DirectionalFocusIntent(direction)) : _move(null));
    });
  }
}

/// Struttura comune delle schermate: contenuto a tutto schermo, comandi e barra che li spiega.
class PadScreen extends StatelessWidget {
  const PadScreen({super.key, required this.child, required this.hints, this.menuLabel = 'Menu', this.on = const {}});

  final Widget child;
  final List<(String, String)> hints;
  final String menuLabel;
  final Map<Pad, VoidCallback> on;

  static const _keys = {
    SingleActivator(LogicalKeyboardKey.escape): PadIntent(Pad.b),
    SingleActivator(LogicalKeyboardKey.backspace): PadIntent(Pad.b),
    SingleActivator(LogicalKeyboardKey.keyX): PadIntent(Pad.x),
    SingleActivator(LogicalKeyboardKey.keyY): PadIntent(Pad.y),
    SingleActivator(LogicalKeyboardKey.keyQ): PadIntent(Pad.left),
    SingleActivator(LogicalKeyboardKey.keyE): PadIntent(Pad.right),
    SingleActivator(LogicalKeyboardKey.keyM): PadIntent(Pad.menu),
    SingleActivator(LogicalKeyboardKey.keyP): PadIntent(Pad.quick),
  };

  void _touch(String key) => switch (key) {
        'A' => Controller.send(const ActivateIntent()),
        'B' => on[Pad.b]?.call(),
        'X' => on[Pad.x]?.call(),
        'Y' => on[Pad.y]?.call(),
        '≡' => on[Pad.menu]?.call(),
        Tasto.rapido => on[Pad.quick]?.call(),
        _ => null,
      };

  @override
  Widget build(BuildContext context) => Shortcuts(
        shortcuts: _keys,
        child: Actions(
          actions: {PadIntent: CallbackAction<PadIntent>(onInvoke: (i) => on[i.pad]?.call())},
          child: FocusScope(
            autofocus: true,
            child: Stack(fit: StackFit.expand, children: [
              child,
              Align(
                alignment: Alignment.bottomCenter,
                child: BarraComandi(menu: on.containsKey(Pad.menu) ? menuLabel : null, rapido: on.containsKey(Pad.quick), hints: hints, onTocco: _touch),
              ),
            ]),
          ),
        ),
      );
}
