import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/calibrate.dart';
import 'screens/meter.dart';
import 'screens/tools.dart';
import 'state.dart';
import 'theme.dart';
import 'update.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await app.load();
  runApp(const FilmMeterApp());
}

class FilmMeterApp extends StatelessWidget {
  const FilmMeterApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Film Meter',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const Shell(),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final u = await checkUpdate();
      if (u != null && mounted) await showUpdateDialog(context, u);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        _tab == 0 ? const MeterScreen() : const SizedBox.shrink(),
        const ToolsScreen(),
        const CalibrateScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.speed_outlined), selectedIcon: Icon(Icons.speed, color: kAmber), label: 'Đo sáng'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view, color: kAmber), label: 'Công cụ'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune, color: kAmber), label: 'Hiệu chỉnh'),
        ],
      ),
    );
  }
}
