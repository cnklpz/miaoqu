import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/services.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
  ));
  runApp(const MiaoquApp());
}

class MiaoquApp extends StatelessWidget {
  const MiaoquApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '逗猫神器',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const LoadingScreen(),
    );
  }
}

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({super.key});

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen> {
  double _progress = 0;
  String _label = '准备中';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await services.load((p, l) {
        if (mounted) {
          setState(() {
            _progress = p;
            _label = l;
          });
        }
      });
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => const HomeScreen(),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.asset('assets/images/icon/app_icon.png', width: 96, height: 96,
                  errorBuilder: (_, _, _) => const Icon(Icons.pets, size: 72)),
            ),
            const SizedBox(height: 20),
            const Text('逗猫神器', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 28),
            if (_error == null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _progress),
                  duration: const Duration(milliseconds: 200),
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 6,
                    color: Colors.black,
                    backgroundColor: const Color(0xFFEAEAEA),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text('$_label  ${(_progress * 100).round()}%', style: const TextStyle(color: Color(0xFF777777), fontSize: 13)),
            ] else ...[
              Text('加载失败：$_error', textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFB00020))),
              const SizedBox(height: 12),
              OutlinedButton(
                  onPressed: () {
                    setState(() => _error = null);
                    _load();
                  },
                  child: const Text('重试')),
            ],
          ]),
        ),
      ),
    );
  }
}
