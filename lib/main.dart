import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/calibrate.dart';
import 'screens/meter.dart';
import 'screens/rolls.dart';
import 'screens/tools.dart';
import 'state.dart';
import 'theme.dart';
import 'rolls.dart';
import 'update.dart';
import 'whatsnew.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await app.load();
  await rollStore.load();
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
      await maybeShowWhatsNew(context);
      if (!mounted) return;
      final u = await checkUpdate();
      if (u != null && mounted) await showUpdateDialog(context, u);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        MeterScreen(active: _tab == 0),
        const RollsScreen(),
        const ToolsScreen(),
        const CalibrateScreen(),
      ]),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: const BoxDecoration(color: kBg, border: Border(top: BorderSide(color: kLine))),
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(children: [
            for (final (i, name) in const [(0, 'Đo sáng'), (1, 'Cuộn phim'), (2, 'Công cụ'), (3, 'Hiệu chỉnh')])
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _tab = i),
                  style: TextButton.styleFrom(foregroundColor: kText, minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 4)),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: arch(15, weight: _tab == i ? 700 : 400, color: _tab == i ? kText : kMuted))),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
