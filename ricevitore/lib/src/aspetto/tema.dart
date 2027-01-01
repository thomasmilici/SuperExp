import 'package:flutter/widgets.dart';

/// Colori, caratteri, misure e durate. Nessun altro file contiene valori di aspetto fissi.
abstract final class Tema {
  /// Tutto ciò che è selezionato è acceso: questo colore dietro, [nero] sopra.
  static const acceso = Color(0xFFF4FBFF);
  static const nero = Color(0xFF071018);
  static const neroTenue = Color(0xFF3A4A5C);
  static const testo = Color(0xFFF1F5FB);
  static const testoTenue = Color(0xFFC3CDDD);
  static const buono = Color(0xFF7FE0A8);
  static const attenzione = Color(0xFFFFC24D);

  /// Bordo degli elementi non selezionati.
  static const filo = Color(0x38F4FBFF);
  static const velo = Color(0x24F4FBFF);

  /// Solo nel marchio e negli avanzamenti.
  static const sfumatura = LinearGradient(colors: [Color(0xFF8B8FF8), Color(0xFF6F9BF9), Color(0xFF4FD6F7)]);

  static const margine = 96.0;

  /// Schermo più alto che largo, come un tablet in verticale: ciò che sta di fianco va messo sotto.
  static bool stretto(BuildContext context) => MediaQuery.sizeOf(context).width < 1400;

  /// Telefoni, e tablet in verticale o quasi quadrati: gli elementi più grandi vanno accorciati.
  static bool fitto(BuildContext context) => MediaQuery.sizeOf(context).shortestSide < 1079 || MediaQuery.sizeOf(context).width < 1919;
  static const raggio = 10.0;

  static const breve = Duration(milliseconds: 220);
  static const media = Duration(milliseconds: 420);
  static const lunga = Duration(milliseconds: 900);
  static const curva = Cubic(.2, .8, .2, 1);
  static const entrata = Cubic(.22, 1, .36, 1);

  static const base = TextStyle(
      fontFamily: 'Manrope', color: testo, fontSize: 28, height: 1.4, fontWeight: FontWeight.w500,
      fontFeatures: [FontFeature.tabularFigures()], decoration: TextDecoration.none);
  static final tenue = base.copyWith(color: testoTenue);
  static final grande = base.copyWith(fontSize: 32, height: 1.45);

  /// Anybody ha un asse di larghezza: i titoli si allargano invece di rimpicciolire.
  static TextStyle titolo(double corpo, {double larghezza = 100, double peso = 800, Color colore = testo}) => TextStyle(
      fontFamily: 'Anybody', color: colore, fontSize: corpo, height: .94, letterSpacing: corpo * -.015,
      fontVariations: [FontVariation('wdth', larghezza), FontVariation('wght', peso)],
      // Senza le cifre tabulari di [base], altrimenti il testo è più largo di come lo misura chi sceglie la larghezza.
      fontFeatures: const [], decoration: TextDecoration.none);
}

/// I tre colori che un gioco dà alla stanza.
@immutable
class Tinte {
  const Tinte({required this.fondo, required this.piano, required this.luce});

  static const neutre = Tinte(fondo: Color(0xFF070C1A), piano: Color(0xFF16203A), luce: Color(0xFFC9ECFF));

  final Color fondo, piano, luce;

  /// La stanza con il PC spento: stessi toni, senza colore.
  Tinte get spente => Tinte(fondo: _grigio(fondo), piano: _grigio(piano), luce: _grigio(luce));

  static Color _grigio(Color c) => HSLColor.fromColor(c).withSaturation(.06).toColor();

  static Tinte lerp(Tinte a, Tinte b, double t) => identical(a, b) || t >= 1
      ? b
      : Tinte(fondo: Color.lerp(a.fondo, b.fondo, t)!, piano: Color.lerp(a.piano, b.piano, t)!, luce: Color.lerp(a.luce, b.luce, t)!);

  @override
  bool operator ==(Object other) => other is Tinte && other.fondo == fondo && other.piano == piano && other.luce == luce;
  @override
  int get hashCode => Object.hash(fondo, piano, luce);
}
