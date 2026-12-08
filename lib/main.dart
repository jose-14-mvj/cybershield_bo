import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/app_theme.dart';
import 'providers/security_provider.dart';
import 'screens/main_navigation.dart';

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => SecurityProvider(),
      child: const CyberShieldApp(),
    ),
  );
}

class CyberShieldApp extends StatelessWidget {
  const CyberShieldApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CyberShield BO - AntiPhishing IA',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.cyberTheme,
      home: const MainNavigation(),
    );
  }
}
