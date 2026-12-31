import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Codice mostrato da ricevitore e PC. Dipende dal certificato visto da qui: con un intermediario i due codici differiscono.
/// Deve restare identico a `Pairing.Code` del trasmettitore.
String pairingCode(List<int> certificateFingerprint, List<int> receiverNonce, List<int> hostNonce) {
  final hash = sha256.convert([...utf8.encode('superexp-abbinamento-1'), ...certificateFingerprint, ...receiverNonce, ...hostNonce]).bytes;
  final value = hash.take(8).fold(BigInt.zero, (v, b) => (v << 8) | BigInt.from(b));
  return (value % BigInt.from(1000000)).toString().padLeft(6, '0');
}
