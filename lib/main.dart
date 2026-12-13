import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

typedef NoteMap = Map<String, dynamic>;

const String _openRouterUrl = 'https://openrouter.ai/api/v1/chat/completions';
const String _defaultModel = 'openrouter/free';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StudyAiApp());
}

class StudyAiApp extends StatelessWidget {
  const StudyAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مساعد الدراسة الذكي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
        useMaterial3: true,
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: StudyHomeShell(),
      ),
    );
  }
}

class StudyHomeShell extends StatefulWidget {
  const StudyHomeShell({super.key});

  @override
  State<StudyHomeShell> createState() => _StudyHomeShellState();
}

class _StudyHomeShellState extends State<StudyHomeShell> {
  int _tabIndex = 0;
  SharedPreferencesWithCache? _prefs;

  String _apiKey = '';
  String _modelName = _defaultModel;
  List<NoteMap> _notes = [];

  String _mode = 'شرح مبسط';
  final List<String> _modes = ['شرح مبسط', 'تلخيص', 'أسئلة مراجعة'];

  final TextEditingController _promptCtrl = TextEditingController();
  String _answerText = '';
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedData() async {
    final cache = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {'openrouter_api_key', 'openrouter_model', 'study_notes_json'},
      ),
    );
    final savedKey = cache.getString('openrouter_api_key') ?? '';
    final savedModel = cache.getString('openrouter_model');
    final rawNotes = cache.getString('study_notes_json');

    List<NoteMap> parsed = [];
    if (rawNotes != null && rawNotes.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawNotes) as List<dynamic>;
        parsed = decoded.map((e) => NoteMap.from(e as Map)).toList();
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _prefs = cache;
        _apiKey = savedKey;
        _modelName = (savedModel == null || savedModel.trim().isEmpty)
            ? _defaultModel
            : savedModel.trim();
        _notes = parsed;
      });
    }
  }

  Future<void> _saveSettings(String key, String model) async {
    final cleanKey = key.trim();
    final cleanModel = model.trim().isEmpty ? _defaultModel : model.trim();
    setState(() {
      _apiKey = cleanKey;
      _modelName = cleanModel;
    });
    await _prefs?.setString('openrouter_api_key', cleanKey);
    await _prefs?.setString('openrouter_model', cleanModel);
  }

  Future<void> _saveNote() async {
    if (_answerText.trim().isEmpty) return;
    final topic = _promptCtrl.text.trim().isEmpty
        ? 'ملاحظة دراسية'
        : _promptCtrl.text.trim();
    final shortTitle = topic.length > 45 ? '${topic.substring(0, 45)}...' : topic;

    final note = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'mode': _mode,
      'title': shortTitle,
      'content': _answerText.trim(),
      'date': DateTime.now().toString().substring(0, 16),
    };

    setState(() {
      _notes.insert(0, note);
    });
    await _prefs?.setString('study_notes_json', jsonEncode(_notes));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الملاحظة على هاتفك')),
      );
    }
  }

  Future<void> _deleteNote(String id) async {
    setState(() {
      _notes.removeWhere((n) => n['id'] == id);
    });
    await _prefs?.setString('study_notes_json', jsonEncode(_notes));
  }

  String _systemInstructionForMode() {
    switch (_mode) {
      case 'تلخيص':
        return 'أنت مساعد دراسي ذكي. لخّص المادة الدراسية باللغة العربية الفصحى الواضحة على شكل نقاط منظمة وسهلة الحفظ للمراجعة.';
      case 'أسئلة مراجعة':
        return 'أنت مساعد دراسي ذكي. أنشئ أسئلة مراجعة متنوعة (اختيار من متعدد وأسئلة قصيرة) باللغة العربية بناءً على النص المدخل، مع ذكر الإجابات الصحيحة بوضوح في النهاية.';
      default:
        return 'أنت مساعد دراسي ذكي. اشرح المفهوم أو الدرس باللغة العربية بأسلوب مبسط ومتدرج مع أمثلة واضحة تناسب الطالب.';
    }
  }

  Future<void> _askAi() async {
    final question = _promptCtrl.text.trim();
    if (question.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب سؤالاً أو فقرة دراسية أولاً')),
      );
      return;
    }

    if (_apiKey.trim().isEmpty) {
      setState(() => _tabIndex = 2);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أدخل مفتاح OpenRouter في تبويب الإعدادات أولاً')),
      );
      return;
    }

    setState(() {
      _loading = true;
      _answerText = '';
    });

    try {
      final response = await http.post(
        Uri.parse(_openRouterUrl),
        headers: {
          'Authorization': 'Bearer ${_apiKey.trim()}',
          'Content-Type': 'application/json',
          'HTTP-Referer': 'https://github.com/study-ai-assistant',
          'X-Title': 'Study AI Assistant',
        },
        body: jsonEncode({
          'model': _modelName.trim().isEmpty ? _defaultModel : _modelName.trim(),
          'messages': [
            {'role': 'system', 'content': _systemInstructionForMode()},
            {'role': 'user', 'content': question},
          ],
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = decoded['choices'] as List<dynamic>? ?? [];
        String reply = 'لم يتم استلام نص من النموذج.';
        if (choices.isNotEmpty) {
          final first = choices.first as Map<String, dynamic>;
          final msg = first['message'] as Map<String, dynamic>?;
          reply = (msg?['content'] ?? reply).toString().trim();
        }
        if (mounted) {
          setState(() => _answerText = reply);
        }
      } else {
        if (mounted) {
          setState(() {
            _answerText =
                'تعذر إكمال الطلب (رمز الاستجابة ${response.statusCode}). تحقق من صلاحية المفتاح أو اسم النموذج في الإعدادات.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _answerText = 'حدث خطأ في الاتصال بالشبكة: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _buildAssistantTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            children: _modes.map((m) {
              return ChoiceChip(
                label: Text(m),
                selected: _mode == m,
                onSelected: (_) => setState(() => _mode = m),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _promptCtrl,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: 'اكتب الموضوع الدراسي، فقرة للدرس، أو سؤالاً للمراجعة...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _loading ? null : _askAi,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(_loading ? 'جاري التفكير...' : 'اسأل المساعد الدراسي'),
          ),
          if (_answerText.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _mode,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.indigo,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _saveNote,
                          icon: const Icon(Icons.bookmark_add),
                          label: const Text('حفظ'),
                        ),
                      ],
                    ),
                    const Divider(),
                    SelectableText(
                      _answerText,
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildNotesTab() {
    if (_notes.isEmpty) {
      return const Center(
        child: Text('لا توجد ملاحظات محفوظة بعد'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _notes.length,
      itemBuilder: (context, index) {
        final note = _notes[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ExpansionTile(
            title: Text(
              note['title']?.toString() ?? '',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text('${note['mode']} • ${note['date'] ?? ''}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => _deleteNote(note['id'].toString()),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SelectableText(
                    note['content']?.toString() ?? '',
                    style: const TextStyle(height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSettingsTab() {
    final keyCtrl = TextEditingController(text: _apiKey);
    final modelCtrl = TextEditingController(text: _modelName);
    bool obscure = true;

    return StatefulBuilder(
      builder: (ctx, setLocalState) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إعدادات OpenRouter',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'مفتاح API (sk-or-...)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                    onPressed: () => setLocalState(() => obscure = !obscure),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: modelCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم النموذج (مثال: openrouter/free)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () async {
                  await _saveSettings(keyCtrl.text, modelCtrl.text);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('تم حفظ الإعدادات بنجاح')),
                    );
                  }
                },
                icon: const Icon(Icons.save),
                label: const Text('حفظ الإعدادات'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildAssistantTab(),
      _buildNotesTab(),
      _buildSettingsTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'مساعد الدراسة الذكي',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.school),
            label: 'المساعد',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks),
            label: 'ملاحظاتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}
