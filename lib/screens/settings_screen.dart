import 'package:material_ui/material_ui.dart';

import '../services/backend_api.dart';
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
  bool _checking = false;
  String? _connectionMessage;
  bool? _connected;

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
  void dispose() {
    _base.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _checkConnection() async {
    setState(() {
      _checking = true;
      _connectionMessage = null;
      _connected = null;
    });
    try {
      await widget.store.save(baseUrl: _base.text, apiKey: _key.text);
      final healthy = await BackendApi(widget.store).health();
      if (mounted) {
        setState(() {
          _connected = healthy;
          _connectionMessage =
              healthy ? 'الاتصال بالخادم يعمل بنجاح' : 'الخادم غير متاح حالياً';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _connected = false;
          _connectionMessage = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('إعدادات الاتصال')),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('رابط الخادم الخلفي'),
                  TextField(
                    controller: _base,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText: 'https://example.onrender.com',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('مفتاح API'),
                  TextField(
                    controller: _key,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      hintText: 'X-API-Key (اختياري)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _checking ? null : _checkConnection,
                    icon: _checking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('اختبار الاتصال'),
                  ),
                  if (_connectionMessage != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Icon(
                            _connected == true
                                ? Icons.check_circle
                                : Icons.error_outline,
                            color: _connected == true
                                ? Colors.green
                                : Colors.redAccent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_connectionMessage!)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () async {
                      await widget.store.save(
                        baseUrl: _base.text,
                        apiKey: _key.text,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم حفظ الإعدادات')),
                        );
                        Navigator.pop(context);
                      }
                    },
                    child: const Text('حفظ الإعدادات'),
                  ),
                ],
              ),
      );
}
