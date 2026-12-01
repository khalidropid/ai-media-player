import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'services/settings_store.dart';

class AiMediaPlayerApp extends StatelessWidget {
  const AiMediaPlayerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AI Media Player',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4)),
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF101116),
        ),
        home: const HomeScreen(),
      );
}
