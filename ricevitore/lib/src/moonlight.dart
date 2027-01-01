import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

/// Il programma e le parole che vanno prima di ogni comando.
typedef Command = (String, List<String>);

const flatpakMoonlight = 'com.moonlight_stream.Moonlight';

/// Dove lo script di installazione mette Moonlight se manca Flatpak: accanto alla cartella di SuperExp.
String get ownMoonlight => p.join(p.dirname(p.dirname(Platform.resolvedExecutable)), 'moonlight', 'AppRun');

enum MoonlightInstall { done, denied, failed }

/// Installa Moonlight con gli stessi script dell'installazione, che stanno accanto al programma.
Future<MoonlightInstall> installMoonlight() async {
  final folder = p.dirname(Platform.resolvedExecutable);
  final code = Platform.isWindows
      ? await runQuietly('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', p.join(folder, 'moonlight.ps1')])
      : await runQuietly('bash', [p.join(folder, 'installa.sh'), '--solo-moonlight']);
  return switch (code) { 0 => MoonlightInstall.done, 5 => MoonlightInstall.denied, _ => MoonlightInstall.failed };
}

/// Vero se Moonlight è già abbinato ad Apollo su quel PC.
Future<bool> isLinked(Command moonlight, String host) async {
  final (program, prefix) = moonlight;
  return await runQuietly(program, [...prefix, 'list', host], limit: const Duration(seconds: 20)) == 0;
}

/// Abbina Moonlight ad Apollo senza scrivere nulla: il codice lo sceglie SuperExp e [deliver] lo consegna al PC,
/// che risponde falso finché Moonlight non ha bussato ad Apollo.
Future<bool> linkMoonlight(Command moonlight, String host, Future<bool> Function(String pin) deliver, {Duration limit = const Duration(seconds: 40)}) async {
  final (program, prefix) = moonlight;
  final pin = Random.secure().nextInt(10000).toString().padLeft(4, '0');
  final process = await _start(program, [...prefix, 'pair', host, '--pin', pin]);
  final until = DateTime.now().add(limit);
  try {
    while (!await deliver(pin)) {
      if (DateTime.now().isAfter(until)) return false;
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    // Moonlight salva l'abbinamento un attimo dopo: chiuderlo prima lo farebbe perdere.
    for (var i = 0; i < 10; i++) {
      if (await isLinked(moonlight, host)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  } finally {
    // La sua finestra resterebbe aperta ad aspettare un tasto.
    process.kill();
    if (program == 'flatpak') await runQuietly('flatpak', ['kill', flatpakMoonlight]);
  }
}

/// Codice d'uscita, oppure null se il programma non c'è o non finisce entro [limit].
Future<int?> runQuietly(String program, List<String> arguments, {Duration? limit}) async {
  try {
    final process = await _start(program, arguments);
    if (limit == null) return await process.exitCode;
    return await process.exitCode.timeout(limit);
  } on ProcessException {
    return null;
  } on TimeoutException {
    return null;
  }
}

// Se nessuno legge l'uscita, dopo un po' il programma si bloccherebbe.
Future<Process> _start(String program, List<String> arguments) async {
  final process = await Process.start(program, arguments);
  unawaited(process.stdout.drain<void>());
  unawaited(process.stderr.drain<void>());
  return process;
}
