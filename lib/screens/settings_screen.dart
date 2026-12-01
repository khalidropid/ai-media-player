import 'package:material_ui/material_ui.dart';
import '../services/settings_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final SettingsStore store;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _base = TextEditingController();
  final _key = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _base.text = await widget.store.baseUrl();
    _key.text = await widget.store.apiKey();
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() { _base.dispose(); _key.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات الاتصال')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(padding: const EdgeInsets.all(16), children: [
      const Text('رابط الخادم الخلفي'),
      TextField(controller: _base, keyboardType: TextInputType.url, decoration: const InputDecoration(hintText: 'https://example.onrender.com')),
      const SizedBox(height: 20),
      const Text('مفتاح API (اختياري إذا لم يكن الخادم يتطلبه)'),
      TextField(controller: _key, obscureText: true, decoration: const InputDecoration(hintText: 'X-API-Key')),
      const SizedBox(height: 24),
      FilledButton(onPressed: () async {
        await widget.store.save(baseUrl: _base.text, apiKey: _key.text);
        if (context.mounted) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات'))); Navigator.pop(context); }
      }, child: const Text('حفظ')),
    ]),
  );
}
