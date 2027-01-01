import 'dart:math';

import 'package:flutter/widgets.dart';

import 'tema.dart';

/// Titolo che si allarga finché riempie lo spazio: "Abissi" diventa larghissimo, un titolo lungo si stringe.
class Titolo extends StatelessWidget {
  const Titolo(this.testo, {super.key, required this.larghezza, this.corpo = 128, this.colore = Tema.testo});
  final String testo;
  final double larghezza, corpo;
  final Color colore;

  static final _misure = <(String, double, double), (double, double, int)>{};

  /// Larghezza dell'asse, corpo e righe da usare.
  static (double, double, int) misura(String testo, double larghezza, double corpo) {
    if (_misure.length > 400) _misure.clear();
    return _misure[(testo, larghezza, corpo)] ??= _calcola(testo, larghezza, corpo);
  }

  static (double, double, int) _calcola(String testo, double larghezza, double corpo) {
    if (_lungo(testo, Tema.titolo(corpo, larghezza: 62)) > larghezza) {
      // Su più righe serve un carattere meno stretto, e più piccolo se le righe sono troppe.
      for (final (q, righe) in [(.86, 2), (.7, 2), (.56, 3)]) {
        final prova = TextPainter(text: TextSpan(text: testo, style: Tema.titolo(corpo * q, larghezza: 76)), textDirection: TextDirection.ltr, maxLines: righe)..layout(maxWidth: larghezza);
        final entra = !prova.didExceedMaxLines && prova.width <= larghezza;
        prova.dispose();
        if (entra || righe == 3) return (76, corpo * q, righe);
      }
    }
    final asse = adatta(testo, larghezza, corpo, minimo: 62);
    final cresce = min(larghezza / _lungo(testo, Tema.titolo(corpo, larghezza: asse)), 1.4);
    return (asse, cresce > 1.03 ? corpo * cresce * .995 : corpo, 1);
  }

  /// L'asse di larghezza più ampio con cui [testo] sta in una riga.
  static double adatta(String testo, double larghezza, double corpo, {double minimo = 50, double peso = 800}) {
    var a = minimo, b = 150.0;
    if (_lungo(testo, Tema.titolo(corpo, larghezza: b, peso: peso)) <= larghezza) return b;
    while (b - a > 1) {
      final m = (a + b) / 2;
      _lungo(testo, Tema.titolo(corpo, larghezza: m, peso: peso)) <= larghezza ? a = m : b = m;
    }
    return a;
  }

  static double _lungo(String testo, TextStyle stile) {
    final p = TextPainter(text: TextSpan(text: testo, style: stile), textDirection: TextDirection.ltr)..layout();
    final w = p.width;
    p.dispose();
    return w;
  }

  @override
  Widget build(BuildContext context) {
    final larghezza = min(this.larghezza, MediaQuery.sizeOf(context).width - 2 * Tema.margine);
    final (asse, corpoGiusto, righe) = misura(testo, larghezza, corpo);
    return SizedBox(
      width: larghezza + 8,
      child: Semantics(
        header: true,
        child: Text(testo, maxLines: righe, softWrap: righe > 1, overflow: TextOverflow.ellipsis, style: Tema.titolo(corpoGiusto, larghezza: asse, colore: colore)),
      ),
    );
  }
}
