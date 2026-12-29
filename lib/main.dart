import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'osc_service.dart';
import 'screens/surface_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(OscService());
  await state.init();
  runApp(OscMagicianApp(state: state));
}

class OscMagicianApp extends StatefulWidget {
  const OscMagicianApp({super.key, required this.state});

  final AppState state;

  @override
  State<OscMagicianApp> createState() => _OscMagicianAppState();
}

class _OscMagicianAppState extends State<OscMagicianApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Also fires when a system dialog, such as Local Network access, closes.
    _lifecycle = AppLifecycleListener(onResume: widget.state.reconnectOsc);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: widget.state,
      child: MaterialApp(
        title: 'OSC Magician',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.teal,
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: const SurfacePage(),
      ),
    );
  }
}
