import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'comuni.dart';
import 'negozio.dart';
import 'rapido.dart';
import 'scheda.dart';

/// Tastiera su schermo a sinistra, giochi trovati a destra. Si può scrivere anche con una tastiera vera.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.store});

  /// Il launcher nel cui catalogo si cerca. Senza, si cerca nella libreria.
  final String? store;
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _rows = ['1234567890', 'qwertyuiop', 'asdfghjkl’', 'zxcvbnm-.:'];
  static const _width = 950.0, _gap = 12.0, _longest = 24;

  /// Attorno alle locandine, per il bordo di quella scelta.
  static const _edge = 22.0;

  final _keys = FocusNode(canRequestFocus: false, skipTraversal: true), _results = FocusNode(canRequestFocus: false, skipTraversal: true);
  FocusNode? _lastKey;
  String _text = '';
  bool _inResults = false;

  @override
  void dispose() {
    _keys.dispose();
    _results.dispose();
    super.dispose();
  }

  void _write(String c) {
    if (_text.length < _longest && (c != ' ' || _text.isNotEmpty && !_text.endsWith(' '))) setState(() => _text += c);
  }

  void _erase() {
    if (_text.isNotEmpty) setState(() => _text = _text.substring(0, _text.length - 1));
  }

  void _toResults() {
    final first = _results.traversalDescendants.firstOrNull;
    if (first == null || _inResults) return;
    _lastKey = FocusManager.instance.primaryFocus;
    first.requestFocus();
  }

  void _toKeys() {
    if (_inResults) (_lastKey ?? _keys.traversalDescendants.first).requestFocus();
  }

  // Le lettere di una tastiera vera sono testo, non i comandi che hanno nelle altre schermate.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isAltPressed || HardwareKeyboard.instance.isMetaPressed) return KeyEventResult.ignored;
    final erase = event.logicalKey == LogicalKeyboardKey.backspace;
    final c = event.character?.toLowerCase().replaceAll("'", '’');
    final letter = c != null && RegExp(r'^[\p{L}\p{N} ’.:-]$', unicode: true).hasMatch(c);
    if (!erase && !letter) return KeyEventResult.ignored;
    if (event is! KeyUpEvent) {
      _toKeys(); // il gioco selezionato può sparire dai risultati
      erase ? _erase() : _write(c!);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final store = {if (widget.store != null) for (final g in state.storeOf(widget.store!)) g.id: g};
    final found = searchGames(widget.store == null ? state.games : [for (final g in store.values) Game(id: g.id, title: g.title)], _text);
    const key = (_width - 9 * _gap) / 10;
    Widget row(List<Widget> keys) => Padding(
          padding: const EdgeInsets.only(bottom: _gap),
          child: Row(children: [for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: _gap), k]]),
        );
    Widget long(int columns, String label, VoidCallback onPressed) => SizedBox(width: columns * (key + _gap) - _gap, child: Lettera(label, onPressed: onPressed));

    return PadScreen(
      on: {
        Pad.b: () => back(context),
        Pad.quick: () => openPanel(context, const QuickPanel()),
        Pad.x: _inResults ? () {} : _erase,
        Pad.y: _inResults ? () {} : () => _write(' '),
        Pad.left: _toKeys,
        Pad.right: _toResults,
      },
      hints: _inResults
          ? const [('A', 'Scheda'), ('L1', 'Tastiera'), ('B', 'Indietro')]
          : [const ('A', 'Scrivi'), const ('X', 'Cancella'), const ('Y', 'Spazio'), if (found.isNotEmpty) const ('R1', 'Risultati'), const ('B', 'Indietro')],
      child: Stanza(
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const StatusBar(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Focus(
                    focusNode: _keys,
                    child: SizedBox(
                      width: _width,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const SizedBox(height: 84),
                        _Written(_text),
                        const SizedBox(height: 54),
                        for (final letters in _rows)
                          row([
                            for (final c in letters.split(''))
                              SizedBox(width: key, child: Lettera(c.toUpperCase(), autofocus: c == 'g', onPressed: () => _write(c))),
                          ]),
                        row([long(4, 'Spazio', () => _write(' ')), long(3, 'Cancella', _erase), long(3, 'Fine', () => found.isEmpty ? back(context) : _toResults())]),
                      ]),
                    ),
                  ),
                  const SizedBox(width: 82),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        height: 198,
                        padding: const EdgeInsets.only(left: _edge),
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            _text.trim().isEmpty ? 'Scrivi qualche lettera del titolo.' : found.isEmpty ? 'Nessun gioco con queste lettere.' : found.length == 1 ? '1 gioco trovato.' : '${found.length} giochi trovati.',
                            style: Tema.base,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Focus(
                          focusNode: _results,
                          onFocusChange: (inside) => setState(() => _inResults = inside),
                          child: GridView.builder(
                            // I titoli trovati cambiano a ogni lettera: si riparte dall'alto.
                            key: ValueKey(_text),
                            clipBehavior: Clip.hardEdge,
                            padding: const EdgeInsets.fromLTRB(_edge, 50, _edge, 32),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 32, crossAxisSpacing: 28, childAspectRatio: 2 / 3),
                            itemCount: found.length,
                            itemBuilder: (context, i) => Locandina(
                              key: ValueKey(found[i].id),
                              title: found[i].title, image: store[found[i].id] == null ? state.image(found[i].cover) : state.storeCover(store[found[i].id]!), spenta: state.link == Link.offline,
                              onPressed: () => open(context, store[found[i].id] == null ? GameScreen(found[i].id) : StoreGameScreen(store[found[i].id]!)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 100), // la barra dei comandi non finisce sulle locandine
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Quello che si è scritto, con il segno di dove si scrive.
class _Written extends StatelessWidget {
  const _Written(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        height: 110,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Tema.acceso, width: 4))),
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(children: [
            Text(text, style: Tema.titolo(80, larghezza: 112).copyWith(height: 1.1)),
            Container(width: 5, height: 74, margin: const EdgeInsets.only(left: 8), color: Stanza.of(context).luce),
          ]),
        ),
      );
}
