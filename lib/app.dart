import 'package:flutter/material.dart';

import 'features/convert/convert_screen.dart';

class ClipKitApp extends StatelessWidget {
  const ClipKitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ClipKit',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(),
      home: const ConvertScreen(),
    );
  }

  ThemeData _buildTheme() {
    const background = Color(0xFF0A0A0A);
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.tealAccent,
        brightness: Brightness.dark,
        surface: background,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
      ),
      useMaterial3: true,
    );
  }
}
