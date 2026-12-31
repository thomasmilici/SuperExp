import 'package:flutter/widgets.dart';

/// Colori, caratteri, misure e durate. Nessun altro file contiene valori di aspetto fissi.
abstract final class Tema {
  static const fondo = Color(0xFF0F141B);
  static const superficie = Color(0xFF1B212B);
  static const superficieAlta = Color(0xFF242A35);
  static const selezionato = Color(0xFF3A4352);
  static const barra = Color(0xFF080B10);
  static const testo = Color(0xFFEEF2FB);
  static const testoTenue = Color(0xFFC3CCE0);
  static const testoSuChiaro = Color(0xFF071022);
  static const fuoco = Color(0xFFFFFFFF);
  static const accento = Color(0xFF4FD6F7);
  static const buono = Color(0xFF72C995);
  static const attenzione = Color(0xFFE2A95C);
  static const sfumatura = LinearGradient(colors: [Color(0xFF4FD6F7), Color(0xFF6F9BF9), Color(0xFF8B8FF8)]);

  static const margine = 96.0;
  static const raggio = 8.0;
  static const raggioGrande = 12.0;
  static const bordoFuoco = 6.0;

  static const breve = Duration(milliseconds: 160);
  static const curva = Cubic(.2, .8, .2, 1);

  static const base = TextStyle(fontFamily: 'Manrope', color: testo, fontSize: 26, height: 1.35, fontWeight: FontWeight.w500, decoration: TextDecoration.none);
  static final titolone = base.copyWith(fontSize: 76, height: 1.15, fontWeight: FontWeight.w700, letterSpacing: -2.2);
  static final titolo = base.copyWith(fontSize: 48, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: -1);
  static final tenue = base.copyWith(color: testoTenue);
  static final numeri = base.copyWith(fontFamily: 'JetBrains Mono', fontSize: 25);
}
