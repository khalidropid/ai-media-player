import 'package:material_ui/material_ui.dart';
import 'screens/home_screen.dart';

class AiMediaPlayerApp extends StatelessWidget {
  const AiMediaPlayerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AI Media Player',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF6750A4),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF101116),
        ),
        builder: (context, child) {
          // ignore: deprecated_member_use
          return MaterialUiCompatibilityBridge(child: child!);
        },
        home: const HomeScreen(),
      );
}
