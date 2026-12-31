import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/archivio.dart';
import 'src/comandi.dart';
import 'src/stato.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(Archive((await getApplicationSupportDirectory()).path));
  final controller = Controller();
  state.addListener(() => controller.enabled = state.launching == null);
  runApp(SuperExpApp(state: state));
  state.start();
}
