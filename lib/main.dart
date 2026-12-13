import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef NoteMap = Map<String, dynamic>;

// =========================================================
// ضع مفتاحك والرابط والنموذج مباشرة هنا لتجنب إدخالهم يدوياً:
// =========================================================
const String _embeddedApiKey = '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';
const String _embeddedBaseUrl = 'https://openrouter.ai/api/v1/chat/completions';
const String _embeddedModel = 'openrouter/free';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StudyAiApp());
}

class StudyAiApp extends StatelessWidget {
  const StudyAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'مساعد الدراسة التفاعلي',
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
  final ImagePicker _picker = ImagePicker();

  String _overrideApiKey = '';
  String _overrideBaseUrl = '';
  String _overrideModel = '';
  List<NoteMap> _notes = [];

  String _mode = 'تلخيص';
  final List<String> _modes = ['شرح مبسط', 'تلخيص', 'أسئلة مراجعة', 'تحليل جدول/شيت'];

  final TextEditingController _promptCtrl = TextEditingController();
  final TextEditingController _followUpCtrl = TextEditingController();

  File? _selectedImage;
  String? _attachedFileName;
  String _attachedFileContent = '';

  String _answerText = '';
  bool _loading = false;

  String get _effectiveApiKey =>
      _overrideApiKey.trim().isNotEmpty ? _overrideApiKey.trim() : _embeddedApiKey.trim();

  String get _effectiveBaseUrl =>
      _overrideBaseUrl.trim().isNotEmpty ? _overrideBaseUrl.trim() : _embeddedBaseUrl.trim();

  String get _effectiveModel =>
      _overrideModel.trim().isNotEmpty ? _overrideModel.trim() : _embeddedModel.trim();

  @override
  void initState() {
    super.initState();
    _loadSavedData();
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    _followUpCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSavedData() async {
    final cache = await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(
        allowList: {
          'override_api_key',
          'override_base_url',
          'override_model',
          'study_notes_json',
        },
      ),
    );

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
        _overrideApiKey = cache.getString('override_api_key') ?? '';
        _overrideBaseUrl = cache.getString('override_base_url') ?? '';
        _overrideModel = cache.getString('override_model') ?? '';
        _notes = parsed;
      });
    }
  }

  Future<void> _saveOverrides(String key, String url, String model) async {
    final k = key.trim();
    final u = url.trim();
    final m = model.trim();
    setState(() {
      _overrideApiKey = k;
      _overrideBaseUrl = u;
      _overrideModel = m;
    });
    await _prefs?.setString('override_api_key', k);
    await _prefs?.setString('override_base_url', u);
    await _prefs?.setString('override_model', m);
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1280,
      );
      if (picked != null && mounted) {
        setState(() {
          _selectedImage = File(picked.path);
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر اختيار الصورة: $e')),
        );
      }
    }
  }

  Future<void> _pickSheetOrDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'tsv', 'txt', 'md', 'json', 'xlsx'],
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      if (picked.path == null) return;

      final file = File(picked.path!);
      final ext = (picked.extension ?? '').toLowerCase();

      String extractedText = '';
      if (ext == 'xlsx') {
        // استخراج المقاطع النصية المقروءة داخل ملف XLSX المضغوط إن أمكن
        final bytes = await file.readAsBytes();
        final latin = latin1.decode(bytes, allowInvalid: true);
        final matches = RegExp(r'<t[^>]*>([^<]+)</t>').allMatches(latin);
        final cells = matches.map((m) => m.group(1)?.trim() ?? '').where((s) => s.isNotEmpty).toList();
        extractedText = cells.isEmpty
            ? 'ملف جدول بيانات XLSX باسم ${picked.name} (حجمه ${bytes.length} بايت). لخّص الفكرة العامة واستخرج أهم العناوين أو الأسئلة الدراسية.'
            : 'بيانات مستخرجة من جدول ${picked.name}:\n${cells.take(250).join(' | ')}';
      } else {
        final rawText = await file.readAsString();
        extractedText = rawText.length > 8000
            ? '${rawText.substring(0, 8000)}\n...(تم اقتصاص الجزء المتبقي للسرعة)'
            : rawText;
      }

      if (mounted) {
        setState(() {
          _attachedFileName = picked.name;
          _attachedFileContent = extractedText;
          if (_promptCtrl.text.trim().isEmpty) {
            _promptCtrl.text = 'لخّص هذا الملف/الشيت الدراسي واستخرج أهم النقاط والأرقام أو الأسئلة:';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر قراءة الملف: $e')),
        );
      }
    }
  }

  Future<void> _saveNote(String textToSave) async {
    final clean = textToSave.trim();
    if (clean.isEmpty) return;

    final baseTitle = _promptCtrl.text.trim().isNotEmpty
        ? _promptCtrl.text.trim()
        : (_attachedFileName ?? (_selectedImage != null ? 'تلخيص صورة دراسية' : 'ملاحظة دراسية'));
    final shortTitle = baseTitle.length > 45 ? '${baseTitle.substring(0, 45)}...' : baseTitle;

    final note = {
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'mode': _mode,
      'title': shortTitle,
      'content': clean,
      'date': DateTime.now().toString().substring(0, 16),
    };

    setState(() {
      _notes.insert(0, note);
    });
    await _prefs?.setString('study_notes_json', jsonEncode(_notes));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الملاحظة في ملاحظاتي')),
      );
    }
  }

  Future<void> _deleteNote(String id) async {
    setState(() {
      _notes.removeWhere((n) => n['id'] == id);
    });
    await _prefs?.setString('study_notes_json', jsonEncode(_notes));
  }

  String _systemPrompt() {
    switch (_mode) {
      case 'تلخيص':
        return 'أنت مساعد دراسي ذكي وتفاعلي. لخّص المحتوى (نصاً أو صورة أو جدولاً/شيتاً) باللغة العربية بأسلوب واضح ومنظم على هيئة نقاط مركزة.';
      case 'أسئلة مراجعة':
        return 'أنت مساعد دراسي ذكي. أنشئ أسئلة مراجعة متنوعة (اختيار من متعدد وأسئلة قصيرة) باللغة العربية بناءً على المحتوى مع ذكر الإجابات بوضوح.';
      case 'تحليل جدول/شيت':
        return 'أنت محلل بيانات دراسية ومساعد تعليمي. حلل بيانات الجدول أو الشيت، أبرز القيم والاتجاهات المهمة، ولخّصها للطالب بوضوح.';
      default:
        return 'أنت مساعد دراسي ذكي. اشرح المادة أو المفهوم باللغة العربية بأسلوب مبسط وتدريجي مع أمثلة عملية.';
    }
  }

  Future<void> _runAiRequest({String? customUserPrompt, bool appendToAnswer = false}) async {
    final userInstruction = (customUserPrompt ?? _promptCtrl.text).trim();
    final hasImage = _selectedImage != null;
    final hasFile = _attachedFileContent.trim().isNotEmpty;

    if (userInstruction.isEmpty && !hasImage && !hasFile) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب سؤالاً أو اختر صورة أو شيتاً دراسياً أولاً')),
      );
      return;
    }

    if (_effectiveApiKey.isEmpty || _effectiveApiKey == 'PUT_YOUR_API_KEY_HERE') {
      setState(() => _tabIndex = 2);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ضع المفتاح في الكود أو في تبويب الإعدادات')),
      );
      return;
    }

    setState(() {
      _loading = true;
      if (!appendToAnswer) {
        _answerText = '';
      }
    });

    try {
      final combinedText = StringBuffer();
      if (userInstruction.isNotEmpty) {
        combinedText.writeln(userInstruction);
      } else {
        combinedText.writeln('لخّص هذا المحتوى الدراسي بوضوح:');
      }
      if (hasFile) {
        combinedText.writeln('\n--- محتوى الملف (${_attachedFileName ?? "شيت"}) ---');
        combinedText.writeln(_attachedFileContent);
      }

      dynamic userContent;
      if (hasImage) {
        final bytes = await _selectedImage!.readAsBytes();
        final b64 = base64Encode(bytes);
        userContent = [
          {
            'type': 'text',
            'text': combinedText.toString().trim(),
          },
          {
            'type': 'image_url',
            'image_url': {
              'url': 'data:image/jpeg;base64,$b64',
            },
          },
        ];
      } else {
        userContent = combinedText.toString().trim();
      }

      final response = await http.post(
        Uri.parse(_effectiveBaseUrl),
        headers: {
          'Authorization': 'Bearer $_effectiveApiKey',
          'Content-Type': 'application/json',
          'HTTP-Referer': 'https://github.com/study-ai-assistant',
          'X-Title': 'Study AI Interactive Assistant',
        },
        body: jsonEncode({
          'model': _effectiveModel,
          'messages': [
            {'role': 'system', 'content': _systemPrompt()},
            {'role': 'user', 'content': userContent},
          ],
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = decoded['choices'] as List<dynamic>? ?? [];
        String reply = 'لم يتم استلام رد نصي من النموذج.';
        if (choices.isNotEmpty) {
          final first = choices.first as Map<String, dynamic>;
          final msg = first['message'] as Map<String, dynamic>?;
          reply = (msg?['content'] ?? reply).toString().trim();
        }
        if (mounted) {
          setState(() {
            _answerText = appendToAnswer && _answerText.isNotEmpty
                ? '$_answerText\n\n---\n**متابعة:**\n$reply'
                : reply;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _answerText =
                'تعذر إكمال الطلب (رمز ${response.statusCode}). تأكد من المفتاح والنموذج في الكود أو الإعدادات.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _answerText = 'خطأ أثناء الاتصال: $e';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _buildQuickActionChips() {
    final actions = [
      ('نقاط سريعة', 'لخّص هذا المحتوى في نقاط مختصرة وواضحة للمراجعة السريعة:'),
      ('اختبار 5 أسئلة', 'أنشئ 5 أسئلة تدريبية متنوعة مع الحلول بناءً على هذا المحتوى:'),
      ('شرح مبسط', 'اشرح هذا المحتوى بأسلوب بسيط جداً كأنك تشرح لطالب يبدأ من الصفر:'),
      ('أهم المفاهيم', 'استخرج أهم المصطلحات أو القوانين أو القيم الأساسية من هذا المحتوى:'),
    ];

    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: actions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final (label, instruction) = actions[i];
          return ActionChip(
            avatar: const Icon(Icons.bolt, size: 16),
            label: Text(label),
            onPressed: _loading ? null : () => _runAiRequest(customUserPrompt: instruction),
          );
        },
      ),
    );
  }

  Widget _buildAssistantTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _modes.map((m) {
              return ChoiceChip(
                label: Text(m),
                selected: _mode == m,
                onSelected: (_) => setState(() => _mode = m),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          _buildQuickActionChips(),
          const SizedBox(height: 12),
          TextField(
            controller: _promptCtrl,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'اكتب سؤالاً أو نصاً دراسياً، أو أرفق صورة / شيتاً بالأسفل...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('صورة من المعرض'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('تصوير بالكاميرا'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : _pickSheetOrDocument,
            icon: const Icon(Icons.table_chart),
            label: Text(
              _attachedFileName == null
                  ? 'إرفاق شيت (CSV / XLSX) أو ملف نصي'
                  : 'الملف المرفق: $_attachedFileName',
            ),
          ),
          if (_selectedImage != null) ...[
            const SizedBox(height: 10),
            Stack(
              alignment: Alignment.topLeft,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    _selectedImage!,
                    height: 180,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: () => setState(() => _selectedImage = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ],
          if (_attachedFileName != null) ...[
            const SizedBox(height: 8),
            Chip(
              avatar: const Icon(Icons.description),
              label: Text(_attachedFileName!),
              onDeleted: () => setState(() {
                _attachedFileName = null;
                _attachedFileContent = '';
              }),
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _loading ? null : () => _runAiRequest(),
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.auto_awesome),
            label: Text(_loading ? 'جاري التحليل والرد...' : 'تحليل وتلخيص الآن'),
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
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'نسخ الإجابة',
                              icon: const Icon(Icons.copy),
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: _answerText));
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('تم نسخ الإجابة')),
                                  );
                                }
                              },
                            ),
                            TextButton.icon(
                              onPressed: () => _saveNote(_answerText),
                              icon: const Icon(Icons.bookmark_add),
                              label: const Text('حفظ'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const Divider(),
                    SelectableText(
                      _answerText,
                      style: const TextStyle(fontSize: 15, height: 1.6),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _followUpCtrl,
                            decoration: const InputDecoration(
                              hintText: 'اسأل سؤالاً إضافياً حول النتيجة...',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          onPressed: _loading
                              ? null
                              : () {
                                  final q = _followUpCtrl.text.trim();
                                  if (q.isEmpty) return;
                                  _followUpCtrl.clear();
                                  _runAiRequest(
                                    customUserPrompt:
                                        'بناءً على الشرح/الملخص السابق:\n$_answerText\n\nأجب عن هذا السؤال المتعلق به: $q',
                                    appendToAnswer: true,
                                  );
                                },
                          icon: const Icon(Icons.send),
                        ),
                      ],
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
    final keyCtrl = TextEditingController(text: _overrideApiKey);
    final urlCtrl = TextEditingController(text: _overrideBaseUrl);
    final modelCtrl = TextEditingController(text: _overrideModel);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'الإعدادات المدمجة حالياً في الكود',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text('الرابط: $_effectiveBaseUrl'),
          Text('النموذج: $_effectiveModel'),
          const Divider(height: 24),
          const Text(
            'تجاوز مؤقت من الهاتف (اختياري)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: keyCtrl,
            decoration: const InputDecoration(
              labelText: 'مفتاح بديل (يُترك فارغاً لاستخدام المفتاح المدمج)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: urlCtrl,
            decoration: const InputDecoration(
              labelText: 'رابط بديل (اختياري)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: modelCtrl,
            decoration: const InputDecoration(
              labelText: 'نموذج بديل (اختياري)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () async {
              await _saveOverrides(keyCtrl.text, urlCtrl.text, modelCtrl.text);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('تم حفظ التفضيلات')),
                );
              }
            },
            icon: const Icon(Icons.save),
            label: const Text('حفظ'),
          ),
        ],
      ),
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
          'مساعد الدراسة التفاعلي',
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
