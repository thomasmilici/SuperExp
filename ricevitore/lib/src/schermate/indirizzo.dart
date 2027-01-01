import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../pc.dart';
import 'comuni.dart';

/// Scrive a mano l'indirizzo del PC, quando la ricerca non lo trova.
class AddressScreen extends StatefulWidget {
  const AddressScreen({super.key});
  @override
  State<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends State<AddressScreen> {
  static const _rows = ['123', '456', '789'];
  static const _gap = 12.0;
  String _text = '192.168.';

  void _write(String c) {
    if (_text.length < 15) setState(() => _text += c);
  }

  void _erase() {
    if (_text.isNotEmpty) setState(() => _text = _text.substring(0, _text.length - 1));
  }

  void _connect() {
    if (!isHomeAddress(_text)) return;
    final state = StateScope.of(context);
    back(context);
    state.search(at: _text);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final erase = event.logicalKey == LogicalKeyboardKey.backspace, c = event.character;
    if (!erase && (c == null || !RegExp(r'^[\d.]$').hasMatch(c))) return KeyEventResult.ignored;
    if (event is! KeyUpEvent) erase ? _erase() : _write(c!);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final narrow = Tema.stretto(context), ready = isHomeAddress(_text);
    Widget key(String label, VoidCallback onPressed, {int columns = 1, bool autofocus = false}) =>
        SizedBox(width: columns * (150 + _gap) - _gap, child: Lettera(label, autofocus: autofocus, onPressed: onPressed));
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.only(bottom: _gap),
          child: Row(mainAxisSize: MainAxisSize.min, children: [for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: _gap), k]]),
        );
    final words = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      const Titolo('Indirizzo del PC', larghezza: 760, corpo: 84),
      const SizedBox(height: 24),
      SizedBox(width: 760, child: Text('È scritto sul PC: apri SuperExp e scegli "Aggiungi un dispositivo". Lascia aperta quella pagina.', style: Tema.grande)),
      const SizedBox(height: 36),
      Text(_text.isEmpty ? ' ' : _text, style: Tema.titolo(80, larghezza: 112, colore: ready ? Tema.testo : Tema.testoTenue).copyWith(height: 1.1)),
    ]);
    final keys = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      for (final digits in _rows) row([for (final c in digits.split('')) key(c, () => _write(c), autofocus: c == '1')]),
      row([key('.', () => _write('.')), key('0', () => _write('0')), key('⌫', _erase)]),
      row([key(ready ? 'Collega' : 'Scrivi tutti i numeri', _connect, columns: 3)]),
    ]);
    return PadScreen(
      on: {Pad.b: () => back(context), Pad.x: _erase, Pad.y: () => _write('.')},
      hints: const [('A', 'Scrivi'), ('X', 'Cancella'), ('Y', 'Punto'), ('B', 'Indietro')],
      child: Stanza(
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Tema.margine, 60, Tema.margine, 110),
            child: Flex(
              direction: narrow ? Axis.vertical : Axis.horizontal,
              mainAxisAlignment: narrow ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
              crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [words, if (narrow) const SizedBox(height: 60), keys],
            ),
          ),
        ),
      ),
    );
  }
}
