import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/config/app_config.dart';
import 'src/screens/jobsinap_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: AppConfig.obsidian,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppConfig.obsidian,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const JobsinApApp());
}

/// Root Material application for JobsinAP.
class JobsinApApp extends StatelessWidget {
  const JobsinApApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppConfig.obsidian,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppConfig.brandCrimson,
          brightness: Brightness.dark,
        ),
      ),
      home: const JobsinApShell(),
    );
  }
}
