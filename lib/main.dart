import 'dart:io';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

void main() => runApp(const VoiceHomeApp());

abstract class DeviceLink {
  Future<bool> setLight(bool on);
}

class WifiLink implements DeviceLink {
  static const String ip = '192.168.1.200';

  @override
  Future<bool> setLight(bool on) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3);
    try {
      final path = on ? 'on' : 'off';
      final request = await client.getUrl(Uri.parse('http://$ip/$path'));
      final response =
          await request.close().timeout(const Duration(seconds: 3));
      await response.drain<void>();
      return response.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}

/// ترجع true للتشغيل، false للإطفاء، null إذا لم يُفهم الأمر.
bool? parseCommand(String text) {
  final clean = text
      .replaceAll(RegExp('[\u064B-\u0652]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ئ', 'ي')
      .replaceAll('ى', 'ي');
  final words = clean.split(RegExp(r'\s+')).toSet();
  bool has(List<String> list) => list.any(words.contains);

  if (has(['لا', 'ما'])) return null;

  const targets = [
    'الضوء', 'ضوء', 'الضو', 'ضو', 'النور', 'نور',
    'الانارة', 'اللمبة', 'اللمبه',
  ];
  if (!has(targets)) return null;

  final on = has(['شغل', 'افتح', 'ضوي', 'ولع']);
  final off = has(['طفي', 'اطفي', 'اغلق', 'سكر']);
  if (on == off) return null;
  return on;
}

class VoiceHomeApp extends StatelessWidget {
  const VoiceHomeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final SpeechToText _speech = SpeechToText();
  final DeviceLink _link = WifiLink();

  bool _lightOn = false;
  bool _ready = false;
  bool _listening = false;
  String _message = 'اضغط الميكروفون وقل: شغّل الضوء';

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    final ok = await _speech.initialize(
      onStatus: (status) {
        if (mounted) setState(() => _listening = status == 'listening');
      },
      onError: (error) {
        if (mounted) {
          setState(() {
            _listening = false;
            _message = 'تعذر السماع: ${error.errorMsg}';
          });
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _ready = ok;
      if (!ok) _message = 'التعرف على الكلام غير متاح، تحقق من إذن الميكروفون';
    });
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _speech.stop();
      return;
    }
    await _speech.listen(
      localeId: 'ar_SY',
      onResult: (result) {
        if (!mounted) return;
        setState(() => _message = result.recognizedWords);
        if (!result.finalResult) return;
        final command = parseCommand(result.recognizedWords);
        if (command == null) {
          setState(
              () => _message = 'لم أفهم الأمر: ${result.recognizedWords}');
        } else {
          _setLight(command);
        }
      },
    );
  }

  Future<void> _setLight(bool on) async {
    final ok = await _link.setLight(on);
    if (!mounted) return;
    setState(() {
      if (ok) _lightOn = on;
      _message = ok
          ? (on ? 'تم تشغيل الإنارة' : 'تم إطفاء الإنارة')
          : 'تعذر الاتصال بالوحدة';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('التحكم الصوتي')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lightbulb,
                  size: 120, color: _lightOn ? Colors.amber : Colors.grey),
              const SizedBox(height: 16),
              Text(_message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 32),
              FloatingActionButton.large(
                onPressed: _ready ? _toggleListening : null,
                child: Icon(_listening ? Icons.stop : Icons.mic),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  FilledButton(
                      onPressed: () => _setLight(true),
                      child: const Text('تشغيل')),
                  OutlinedButton(
                      onPressed: () => _setLight(false),
                      child: const Text('إطفاء')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
