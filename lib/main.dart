import 'dart:convert';
import 'payment_and_contact_sheet.dart';
import 'dart:io';
import 'dart:math';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String kDefaultProxyUrl = 'https://smart-student-ai1.vercel.app/api/chat';
const String kDefaultOpenRouterModel = 'openrouter/free';

const int kFreeDailyLimit = 8;
const int kProDailyLimit = 100;
const int kBonusRewardAttempts = 3;
const List<String> kValidActivationCodes = [
  'STUDY-PRO-2026',
  'SMART-STUDENT',
  'SUDAN-VIP',
];

void main() {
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
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3F51B5),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: MainNavigationScreen(),
      ),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _selectedIndex = 0;
  int _xpPoints = 0;
  List<dynamic> _savedNotes = [];
  String? _pendingNoteReviewText;

  bool _isPro = false;
  int _usedToday = 0;
  int _bonusToday = 0;

  @override
  void initState() {
    super.initState();
    _loadLocalData();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadLocalData() async {
    final prefs = await SharedPreferences.getInstance();
    final xp = prefs.getInt('study_xp_points') ?? 0;
    final notesJson = prefs.getStringList('saved_study_notes') ?? [];
    final isPro = prefs.getBool('is_pro_plan') ?? false;

    final savedDay = prefs.getString('quota_day_key') ?? '';
    final today = _todayKey();
    int used = 0;
    int bonus = 0;

    if (savedDay == today) {
      used = prefs.getInt('quota_used_today') ?? 0;
      bonus = prefs.getInt('quota_bonus_today') ?? 0;
    } else {
      await prefs.setString('quota_day_key', today);
      await prefs.setInt('quota_used_today', 0);
      await prefs.setInt('quota_bonus_today', 0);
    }

    setState(() {
      _xpPoints = xp;
      _savedNotes = notesJson.map((e) => jsonDecode(e)).toList();
      _isPro = isPro;
      _usedToday = used;
      _bonusToday = bonus;
    });
  }

  int get _dailyAllowance {
    final base = _isPro ? kProDailyLimit : kFreeDailyLimit;
    return base + _bonusToday;
  }

  int get _remainingAttempts => max(0, _dailyAllowance - _usedToday);

  Future<bool> _consumeAttempt() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayKey();
    if ((prefs.getString('quota_day_key') ?? '') != today) {
      await prefs.setString('quota_day_key', today);
      await prefs.setInt('quota_used_today', 0);
      await prefs.setInt('quota_bonus_today', 0);
      setState(() {
        _usedToday = 0;
        _bonusToday = 0;
      });
    }

    if (_remainingAttempts <= 0) {
      return false;
    }

    final nextUsed = _usedToday + 1;
    await prefs.setInt('quota_used_today', nextUsed);
    setState(() {
      _usedToday = nextUsed;
    });
    return true;
  }

  Future<void> _grantBonusAttempts() async {
    final prefs = await SharedPreferences.getInstance();
    final nextBonus = _bonusToday + kBonusRewardAttempts;
    await prefs.setInt('quota_bonus_today', nextBonus);
    setState(() {
      _bonusToday = nextBonus;
    });
  }

  Future<void> _activateProPlan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_pro_plan', true);
    setState(() {
      _isPro = true;
    });
  }

  Future<void> _resetProPlan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_pro_plan', false);
    setState(() {
      _isPro = false;
    });
  }

  Future<void> _addXp(int amount) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _xpPoints += amount;
    });
    await prefs.setInt('study_xp_points', _xpPoints);
  }

  Future<void> _saveNote(String title, String content) async {
    final prefs = await SharedPreferences.getInstance();
    final note = {
      'title': title,
      'content': content,
      'date': DateTime.now().toString().substring(0, 16),
    };
    setState(() {
      _savedNotes.insert(0, note);
    });
    await prefs.setStringList(
      'saved_study_notes',
      _savedNotes.map((e) => jsonEncode(e)).toList(),
    );
    await _addXp(15);
  }

  Future<void> _deleteNote(int index) async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedNotes.removeAt(index);
    });
    await prefs.setStringList(
      'saved_study_notes',
      _savedNotes.map((e) => jsonEncode(e)).toList(),
    );
  }

  void _quizFromNote(String noteContent) {
    setState(() {
      _pendingNoteReviewText = noteContent;
      _selectedIndex = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      AssistantHomePage(
        xpPoints: _xpPoints,
        isPro: _isPro,
        remainingAttempts: _remainingAttempts,
        dailyAllowance: _dailyAllowance,
        onConsumeAttempt: _consumeAttempt,
        onGrantBonusAttempts: _grantBonusAttempts,
        onOpenProSettings: () => setState(() => _selectedIndex = 2),
        onXpEarned: _addXp,
        onSaveNote: _saveNote,
        initialReviewContent: _pendingNoteReviewText,
        onConsumeReviewContent: () {
          setState(() {
            _pendingNoteReviewText = null;
          });
        },
      ),
      NotesPage(
        notes: _savedNotes,
        onDeleteNote: _deleteNote,
        onQuizFromNote: _quizFromNote,
      ),
      SettingsPage(
        isPro: _isPro,
        remainingAttempts: _remainingAttempts,
        dailyAllowance: _dailyAllowance,
        onActivatePro: _activateProPlan,
        onResetPro: _resetProPlan,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.smart_toy_outlined),
            selectedIcon: Icon(Icons.smart_toy),
            label: 'المساعد',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmarks_outlined),
            selectedIcon: Icon(Icons.bookmarks),
            label: 'ملاحظاتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

class AssistantHomePage extends StatefulWidget {
  final int xpPoints;
  final bool isPro;
  final int remainingAttempts;
  final int dailyAllowance;
  final Future<bool> Function() onConsumeAttempt;
  final Future<void> Function() onGrantBonusAttempts;
  final VoidCallback onOpenProSettings;
  final Future<void> Function(int) onXpEarned;
  final Future<void> Function(String title, String content) onSaveNote;
  final String? initialReviewContent;
  final VoidCallback onConsumeReviewContent;

  const AssistantHomePage({
    super.key,
    required this.xpPoints,
    required this.isPro,
    required this.remainingAttempts,
    required this.dailyAllowance,
    required this.onConsumeAttempt,
    required this.onGrantBonusAttempts,
    required this.onOpenProSettings,
    required this.onXpEarned,
    required this.onSaveNote,
    this.initialReviewContent,
    required this.onConsumeReviewContent,
  });

  @override
  State<AssistantHomePage> createState() => _AssistantHomePageState();
}

class _AssistantHomePageState extends State<AssistantHomePage> {
  final TextEditingController _inputController = TextEditingController();
  final TextEditingController _followUpController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _selectedMode = 'شرح مبسط';
  String _resultText = '';
  String _cheerMessage = '';
  bool _isLoading = false;
  File? _selectedImage;
  String? _attachedFileName;
  String? _attachedFileContent;

  final List<String> _modes = [
    'نقاط سريعة',
    'اختبار 5 أسئلة',
    'شرح مبسط',
    'تحدي سريع 🎯',
    'تحليل جدول/شيت',
  ];

  final List<String> _cheers = [
    'عاش يا بطل! خطوة جديدة نحو التفوق 🚀',
    'معلومة في الجيب! استمر بنفس الحماس 💡',
    'أداء رائع! عقلك الآن أقوى بـ +10 نقاط ذكاء 🧠',
    'ممتاز! هل أنت مستعد لسؤال إضافي؟ 🎯',
    'تركيزك اليوم مذهل، واصل التقدم 🌟',
  ];

  @override
  void didUpdateWidget(covariant AssistantHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialReviewContent != null &&
        widget.initialReviewContent!.isNotEmpty) {
      final text = widget.initialReviewContent!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onConsumeReviewContent();
        setState(() {
          _selectedMode = 'اختبار 5 أسئلة';
          _inputController.text = text;
        });
        _sendRequest();
      });
    }
  }

  Future<String> _getProxyUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('proxy_url')?.trim() ?? '';
    if (saved.isNotEmpty) return saved;
    return kDefaultProxyUrl.trim();
  }

  Future<String> _getModel() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('openrouter_model')?.trim() ?? '';
    if (saved.isNotEmpty) return saved;
    return kDefaultOpenRouterModel;
  }

  Future<String> _getTone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('assistant_tone') ?? 'مشجّع ومرح';
  }

  Future<void> _pickImage(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 80);
    if (picked != null) {
      setState(() {
        _selectedImage = File(picked.path);
      });
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'txt', 'md', 'json', 'xlsx'],
    );
    if (result != null && result.files.single.path != null) {
      final file = File(result.files.single.path!);
      String content = '';
      try {
        content = await file.readAsString();
        if (content.length > 6000) {
          content = content.substring(0, 6000);
        }
      } catch (_) {
        content = 'ملف مرفق باسم: ${result.files.single.name}';
      }
      setState(() {
        _attachedFileName = result.files.single.name;
        _attachedFileContent = content;
      });
    }
  }

  String _extractErrorDetail(String rawBody) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map && decoded['error'] != null) {
        final err = decoded['error'];
        if (err is Map) {
          final msg = err['message']?.toString() ?? '';
          final code = err['code']?.toString() ?? '';
          return code.isNotEmpty ? '$msg ($code)' : msg;
        }
        return err.toString();
      }
    } catch (_) {}
    return rawBody.length > 240 ? '${rawBody.substring(0, 240)}...' : rawBody;
  }

  Future<void> _showLimitReachedDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
                child: AlertDialog(
          title: const Text('انتهى رصيد المحاولات اليومية'),
          content: const Text(
            'انتظر حتى الغد أو الترقية إلى الباقة المميزة لزيادة الحد اليومي وتقليل الإعلانات.',
          ),
          actions: [
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                PaymentAndContactSheet.show(ctx);
              },
              icon: const Icon(Icons.payment),
              label: const Text('طريقة الدفع والتواصل'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إغلاق'),
            ),

            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await widget.onGrantBonusAttempts();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'تمت إضافة +$kBonusRewardAttempts محاولات إضافية اليوم 🎉',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.card_giftcard),
              label: const Text('مكافأة +3 محاولات'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onOpenProSettings();
              },
              icon: const Icon(Icons.workspace_premium),
              label: const Text('الباقة المميزة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendRequest({String? followUpQuestion}) async {
    final endpoint = await _getProxyUrl();
    if (endpoint.isEmpty) {
      setState(() {
        _resultText = 'يرجى وضع رابط السيرفر في تبويب الإعدادات.';
      });
      return;
    }

    final userPrompt = followUpQuestion ?? _inputController.text.trim();
    if (userPrompt.isEmpty &&
        _selectedImage == null &&
        _attachedFileContent == null) {
      setState(() {
        _resultText = 'اكتب سؤالاً أو موضوعاً، أو أرفق صورة أو ملفاً للبدء.';
      });
      return;
    }

    final allowed = await widget.onConsumeAttempt();
    if (!allowed) {
      await _showLimitReachedDialog();
      return;
    }

    setState(() {
      _isLoading = true;
      _cheerMessage = '';
    });

    try {
      final model = await _getModel();
      final tone = await _getTone();

      final systemInstruction =
          'أنت روبوت مساعد دراسي عربي ذكي ولطيف. أسلوبك الحالي: $tone. '
          'المطلوب منك تنفيذ وضع: ($_selectedMode) بوضوح وتنظيم وباللغة العربية.';

      final buffer = StringBuffer();
      if (followUpQuestion != null && _resultText.isNotEmpty) {
        buffer.writeln('السياق السابق:\n$_resultText\n');
        buffer.writeln('سؤال إضافي من الطالب:\n$followUpQuestion');
      } else {
        if (userPrompt.isNotEmpty) {
          buffer.writeln('نص الطالب:\n$userPrompt\n');
        }
        if (_attachedFileContent != null) {
          buffer.writeln(
            'محتوى الملف المرفق ($_attachedFileName):\n$_attachedFileContent',
          );
        }
      }

      final List<dynamic> userContent = [
        {'type': 'text', 'text': buffer.toString()},
      ];

      if (_selectedImage != null && followUpQuestion == null) {
        final bytes = await _selectedImage!.readAsBytes();
        final b64 = base64Encode(bytes);
        userContent.add({
          'type': 'image_url',
          'image_url': {'url': 'data:image/jpeg;base64,$b64'},
        });
      }

      final response = await http.post(
        Uri.parse(endpoint),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'messages': [
            {'role': 'system', 'content': systemInstruction},
            {'role': 'user', 'content': userContent},
          ],
        }),
      );

      final bodyText = utf8.decode(response.bodyBytes);
      if (response.statusCode == 200) {
        final data = jsonDecode(bodyText);
        final reply = data['choices']?[0]?['message']?['content']?.toString() ??
            'لم يتم استلام رد.';
        await widget.onXpEarned(10);
        setState(() {
          _resultText = reply;
          _cheerMessage = _cheers[Random().nextInt(_cheers.length)];
          if (followUpQuestion != null) _followUpController.clear();
        });
      } else {
        final detail = _extractErrorDetail(bodyText);
        setState(() {
          _resultText =
              'تعذر إكمال الطلب (رمز ${response.statusCode}).\nتفاصيل السيرفر: $detail';
        });
      }
    } catch (e) {
      setState(() {
        _resultText = 'حدث خطأ أثناء الاتصال بالسيرفر: $e';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = (widget.xpPoints ~/ 50) + 1;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.smart_toy_rounded, size: 22),
            SizedBox(width: 8),
            Text('مساعد الدراسة الذكي'),
          ],
        ),
        centerTitle: true,
        actions: [
          Container(
            margin: const EdgeInsets.only(left: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt, size: 16, color: Colors.amber),
                const SizedBox(width: 4),
                Text(
                  'مستوى $level • ${widget.xpPoints} XP',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: widget.isPro
                    ? Colors.indigo.shade50
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.isPro ? Icons.workspace_premium : Icons.bolt_outlined,
                    size: 18,
                    color: widget.isPro
                        ? Colors.indigo
                        : Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.isPro
                          ? 'الباقة المميزة مفعّلة • المتبقي اليوم: ${widget.remainingAttempts}/${widget.dailyAllowance}'
                          : 'الباقة المجانية • المتبقي اليوم: ${widget.remainingAttempts}/${widget.dailyAllowance}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (!widget.isPro)
                    TextButton(
                      onPressed: widget.onOpenProSettings,
                      child: const Text('ترقية', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _modes.map((mode) {
                final selected = _selectedMode == mode;
                return ChoiceChip(
                  label: Text(mode),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedMode = mode),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _inputController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'اكتب سؤالك أو الصق نص الدرس هنا...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('صورة من المعرض'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('تصوير بالكاميرا'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.table_chart_outlined),
              label: Text(
                _attachedFileName == null
                    ? 'إرفاق شيت (CSV / XLSX) أو ملف نصي'
                    : 'تم إرفاق: $_attachedFileName',
              ),
            ),
            if (_selectedImage != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 18),
                  const SizedBox(width: 6),
                  const Expanded(child: Text('تم إرفاق صورة بنجاح')),
                  TextButton(
                    onPressed: () => setState(() => _selectedImage = null),
                    child: const Text('إزالة'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _isLoading ? null : () => _sendRequest(),
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(_isLoading ? 'جاري التحليل...' : 'تحليل وتلخيص الآن'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            if (_cheerMessage.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Text(
                  _cheerMessage,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
            if (_resultText.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            _selectedMode,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: 'مشاركة',
                            icon: const Icon(Icons.share_outlined),
                            onPressed: () {
                              Share.share(_resultText);
                            },
                          ),
                          IconButton(
                            tooltip: 'نسخ',
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _resultText));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('تم نسخ النتيجة')),
                              );
                            },
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              final title = _inputController.text.trim().isEmpty
                                  ? _selectedMode
                                  : _inputController.text.trim().split('\n').first;
                              await widget.onSaveNote(title, _resultText);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('تم حفظ الملاحظة (+15 XP) 🎉'),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: const Text('حفظ'),
                          ),
                        ],
                      ),
                      const Divider(),
                      SelectableText(
                        _resultText,
                        style: const TextStyle(fontSize: 15, height: 1.6),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _followUpController,
                              decoration: InputDecoration(
                                hintText: 'اسأل سؤالاً إضافياً حول النتيجة...',
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _isLoading
                                ? null
                                : () {
                                    final q = _followUpController.text.trim();
                                    if (q.isNotEmpty) {
                                      _sendRequest(followUpQuestion: q);
                                    }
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
            if (!widget.isPro) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: const Text(
                  'مساحة إعلانية خفيفة • فعّل الباقة المميزة من الإعدادات لزيادة الحد اليومي وتقليل الإعلانات.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class NotesPage extends StatelessWidget {
  final List<dynamic> notes;
  final Future<void> Function(int index) onDeleteNote;
  final void Function(String noteContent) onQuizFromNote;

  const NotesPage({
    super.key,
    required this.notes,
    required this.onDeleteNote,
    required this.onQuizFromNote,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ملاحظاتي المحفوظة'), centerTitle: true),
      body: notes.isEmpty
          ? const Center(
              child: Text(
                'لا توجد ملاحظات محفوظة بعد. احفظ أول ملخص لتحصل على نقاط!',
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(14),
              itemCount: notes.length,
              itemBuilder: (context, index) {
                final note = notes[index] as Map;
                final content = (note['content'] ?? '').toString();
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ExpansionTile(
                    title: Text(
                      (note['title'] ?? 'ملاحظة').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text((note['date'] ?? '').toString()),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'مشاركة',
                          icon: const Icon(Icons.share_outlined),
                          onPressed: () => Share.share(content),
                        ),
                        IconButton(
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => onDeleteNote(index),
                        ),
                      ],
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SelectableText(content),
                            const SizedBox(height: 12),
                            FilledButton.tonalIcon(
                              onPressed: () => onQuizFromNote(content),
                              icon: const Icon(Icons.quiz_outlined),
                              label: const Text('اختبرني في هذه الملاحظة 🎯'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  final bool isPro;
  final int remainingAttempts;
  final int dailyAllowance;
  final Future<void> Function() onActivatePro;
  final Future<void> Function() onResetPro;

  const SettingsPage({
    super.key,
    required this.isPro,
    required this.remainingAttempts,
    required this.dailyAllowance,
    required this.onActivatePro,
    required this.onResetPro,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _proxyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  String _selectedTone = 'مشجّع ومرح';
  String _testStatus = '';
  bool _isTesting = false;

  final List<String> _tones = [
    'مشجّع ومرح',
    'مباشر وسريع',
    'أكاديمي مفصّل',
  ];

  final List<String> _quickModels = [
    'openrouter/free',
    'google/gemma-3-27b-it:free',
    'meta-llama/llama-3.3-70b-instruct:free',
  ];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedProxy = prefs.getString('proxy_url')?.trim() ?? '';
    setState(() {
      _proxyController.text =
          savedProxy.isNotEmpty ? savedProxy : kDefaultProxyUrl;
      _modelController.text =
          prefs.getString('openrouter_model') ?? kDefaultOpenRouterModel;
      _selectedTone = prefs.getString('assistant_tone') ?? 'مشجّع ومرح';
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final cleanedProxy = _proxyController.text.trim();
    await prefs.setString(
      'proxy_url',
      cleanedProxy.isEmpty ? kDefaultProxyUrl : cleanedProxy,
    );
    await prefs.setString(
      'openrouter_model',
      _modelController.text.trim().isEmpty
          ? kDefaultOpenRouterModel
          : _modelController.text.trim(),
    );
    await prefs.setString('assistant_tone', _selectedTone);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الإعدادات بنجاح ✅')),
      );
    }
  }

  Future<void> _redeemCode() async {
    final entered = _codeController.text.trim().toUpperCase();
    if (entered.isEmpty) return;

    if (kValidActivationCodes.contains(entered)) {
      await widget.onActivatePro();
      _codeController.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تفعيل الباقة المميزة بنجاح ⭐')),
        );
      }
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('كود التفعيل غير صحيح')),
      );
    }
  }

  Future<void> _testServerConnection() async {
    setState(() {
      _isTesting = true;
      _testStatus = 'جاري فحص الاتصال بسيرفر Vercel...';
    });

    final endpoint = _proxyController.text.trim().isEmpty
        ? kDefaultProxyUrl.trim()
        : _proxyController.text.trim();
    final model = _modelController.text.trim().isEmpty
        ? kDefaultOpenRouterModel
        : _modelController.text.trim();

    try {
      final response = await http.post(
        Uri.parse(endpoint),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'model': model,
          'max_tokens': 10,
          'messages': [
            {'role': 'user', 'content': 'قل كلمة واحدة: جاهز'},
          ],
        }),
      );

      final bodyText = utf8.decode(response.bodyBytes);
      if (response.statusCode == 200) {
        setState(() {
          _testStatus = 'السيرفر يعمل والمفتاح متصل بنجاح! (رمز 200) ✅';
        });
      } else {
        setState(() {
          _testStatus =
              'فشل الاتصال بالسيرفر (رمز ${response.statusCode}):\n$bodyText';
        });
      }
    } catch (e) {
      setState(() {
        _testStatus = 'خطأ أثناء الاتصال بالسيرفر: $e';
      });
    } finally {
      setState(() {
        _isTesting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.workspace_premium, color: Colors.indigo),
                      const SizedBox(width: 8),
                      Text(
                        widget.isPro
                            ? 'الباقة المميزة (Pro) — مفعّلة'
                            : 'الباقة المجانية (Free)',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'رصيد اليوم المتبقي: ${widget.remainingAttempts} من ${widget.dailyAllowance} محاولة',
                    style: const TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'للتفعيل عبر التحويل المحلي في السودان (مثل بنكك أو المحافظ المحلية)، تواصل مع المطوّر لاستلام كود التفعيل ثم أدخله أدناه.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            hintText: 'أدخل كود التفعيل (مثال: STUDY-PRO-2026)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _redeemCode,
                        child: const Text('تفعيل'),
                      ),
                    ],
                  ),
                  if (widget.isPro) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: widget.onResetPro,
                        child: const Text('العودة إلى الباقة المجانية'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'رابط سيرفر Vercel (/api/chat):',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _proxyController,
            decoration: const InputDecoration(
              hintText: 'https://smart-student-ai1.vercel.app/api/chat',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'اسم النموذج (Model) أو اختر نموذجاً سريعاً:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _quickModels.map((m) {
              return ActionChip(
                label: Text(m, style: const TextStyle(fontSize: 12)),
                onPressed: () {
                  setState(() {
                    _modelController.text = m;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _modelController,
            decoration: const InputDecoration(
              hintText: 'openrouter/free',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'شخصية وأسلوب المساعد:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _selectedTone,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: _tones
                .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedTone = val);
            },
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saveSettings,
            icon: const Icon(Icons.save),
            label: const Text('حفظ الإعدادات'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isTesting ? null : _testServerConnection,
            icon: _isTesting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_done),
            label: Text(_isTesting ? 'جاري الفحص...' : 'اختبار الاتصال بالسيرفر'),
          ),
          if (_testStatus.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                _testStatus,
                style: const TextStyle(fontSize: 13, height: 1.5),
              ),
            ),
          ],
          const SizedBox(height: 24),
          const Center(
            child: Text(
              'مساعد الدراسة الذكي • الإصدار 1.2.0',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
