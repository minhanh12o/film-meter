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
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(color: kBg, border: Border(top: BorderSide(color: kLine))),
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(children: [
            for (final (i, name) in const [(0, 'Đo sáng'), (1, 'Công cụ'), (2, 'Hiệu chỉnh')])
              TextButton(
                onPressed: () => setState(() => _tab = i),
                style: TextButton.styleFrom(foregroundColor: kText, minimumSize: const Size(64, 48), padding: const EdgeInsets.symmetric(horizontal: 12)),
                child: Text(name, style: arch(16, weight: _tab == i ? 700 : 400, color: _tab == i ? kText : kMuted)),
              ),
          ]),
        ),
      ),
    );
  }
}
