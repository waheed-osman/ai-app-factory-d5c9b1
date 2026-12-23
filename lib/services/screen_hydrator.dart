import '../models/ai_profile.dart';
import '../models/project_file.dart';
import 'ai_router.dart';
import 'response_parser.dart';
import 'worker_service.dart';

/// نتيجة مرحلة التوليد متعدد المراحل (استكمال الشاشات غير المكتملة تلقائياً).
class HydrationResult {
  const HydrationResult({
    required this.files,
    required this.found,
    required this.updated,
  });

  final List<ProjectFile> files;
  final List<String> found;
  final List<String> updated;
}

/// يكشف تلقائياً عن شاشات داخل `lib/screens/` أو `lib/pages/` تحتوي على أزرار شكلية أو
/// نصوص مؤقتة (مثل «جاري فتح» أو «قريباً»)، ثم يعيد بناء كل شاشة على حدة في طلب مستقل
/// بميزانية `maxTokens` كاملة مع الحفاظ على الهيكل العام للمشروع وحارس توازن الأقواس.
class ScreenHydrator {
  ScreenHydrator._();

  static final RegExp _stubPattern = RegExp(
    r'جاري\s+فتح|جارٍ\s+فتح|سيتم\s+إضافة|قيد\s+التطوير|قريباً|جاهز\s+للتفعيل|'
    r'coming\s+soon|not\s+implemented|TODO:|onPressed:\s*\(\s*\)\s*\{\s*\}|onTap:\s*\(\s*\)\s*\{\s*\}',
    caseSensitive: false,
  );

  static const String _systemPrompt = '''
أنت مهندس Flutter خبير. مهمتك استكمال وتفعيل شاشة واحدة فقط داخل مشروع Flutter قائم.
القواعد الصارمة:
1. أرجع هذا الملف الواحد فقط بالصيغة الدقيقة:
### FILE: <exact_path>
```dart
... الكود الكامل ...
```
2. حافظ على نفس اسم الكلاس (Class) ونفس معاملات الـ Constructor المستخدمة في الهيكل الحالي حتى لا تنكسر الاستيرادات في باقي المشروع.
3. فعّل كل الأزرار والبطاقات والتبويبات الموجودة في هذه الشاشة بمنطق حقيقي وحالة تفاعلية (StatefulWidget / setState أو المزوّد الموجود) وحفظ محلي إن كانت الحزمة موجودة في pubspec.yaml.
4. ممنوع استخدام SnackBar لعبارات شكلية مثل «جاري فتح» أو «قريباً» أو «سيتم إضافة».
5. ممنوع إضافة حزم جديدة غير موجودة في pubspec.yaml، وممنوع تعديل أو اختراع أسماء ملفات غير موجودة في قائمة الملفات المرفقة.
6. استخدم const بحذر، وتجنّب const قبل أي عنصر يحتوي قيماً غير ثابتة أو .withValues أو Theme.of.
7. اكتب واجهة عربية RTL نظيفة ومتناسقة مع ألوان وثيم المشروع الحالي.
''';

  /// يرجع مسارات الشاشات التي تحتاج تفعيل فعلي (بحد أقصى [max]).
  static List<String> findIncomplete(List<ProjectFile> files, {int max = 4}) {
    final hits = <String>[];
    for (final f in files) {
      final isScreen = (f.path.startsWith('lib/screens/') || f.path.startsWith('lib/pages/')) &&
          f.path.endsWith('.dart');
      if (!isScreen) continue;
      final t = f.text;
      if (_stubPattern.hasMatch(t)) {
        hits.add(f.path);
      }
      if (hits.length >= max) break;
    }
    return hits;
  }

  /// يعيد ملفات المشروع بعد محاولة استكمال الشاشات غير المكتملة واحدة تلو الأخرى.
  static Future<HydrationResult> hydrate({
    required AiRouter router,
    required List<ProjectFile> files,
    required void Function(String line) onLog,
    void Function(String status)? onStatus,
    int maxScreens = 4,
  }) async {
    final targets = findIncomplete(files, max: maxScreens);
    if (targets.isEmpty) {
      return HydrationResult(files: files, found: const [], updated: const []);
    }

    onLog('🧩 التوليد متعدد المراحل: رُصدت ${targets.length} شاشة تحتاج تفعيل حقيقي (${targets.join('، ')}).');

    var current = List<ProjectFile>.of(files);
    final updated = <String>[];
    final pubspec = current.where((f) => f.path == 'pubspec.yaml').map((f) => f.text).firstOrNull ?? '';
    final libPaths = current.where((f) => f.path.startsWith('lib/') && f.path.endsWith('.dart')).map((f) => f.path).toList()
      ..sort();

    for (var i = 0; i < targets.length; i++) {
      final path = targets[i];
      final idx = current.indexWhere((f) => f.path == path);
      if (idx < 0) continue;
      final orig = current[idx];
      onStatus?.call('تفعيل شاشة (${i + 1}/${targets.length}): ${path.split('/').last}');
      onLog('  ↳ [${i + 1}/${targets.length}] تفعيل $path...');

      final user = StringBuffer()
        ..writeln('المطلوب: تفعيل الملف `$path` بالكامل ليصبح شاشة حقيقية تعمل فعلاً بدون أزرار وهمية.')
        ..writeln()
        ..writeln('## ملفات المشروع المتاحة (للاستيراد فقط، لا تخترع غيرها):')
        ..writeln(libPaths.join('\n'))
        ..writeln()
        ..writeln('## pubspec.yaml:')
        ..writeln(pubspec)
        ..writeln()
        ..writeln('## الكود الحالي للملف `$path` (حافظ على اسم الكلاس والـ Constructor):')
        ..writeln('```dart')
        ..writeln(orig.text)
        ..writeln('```');

      try {
        final raw = await router
            .forRole(
              AiRole.edit,
              check: (out) {
                try {
                  final parsed = ResponseParser.parse(out);
                  return parsed.any((f) => f.path == path) ? null : 'الرد لا يحتوي على الملف المطلوب $path';
                } catch (e) {
                  return e.toString();
                }
              },
            )
            .complete(system: _systemPrompt, user: user.toString());

        final parsed = ResponseParser.parse(raw);
        final match = parsed.where((f) => f.path == path).firstOrNull;
        if (match == null || match.text.trim().length < 150) {
          onLog('    ⚠ تجاهلت الرد لـ $path (غير مكتمل).');
          continue;
        }

        // نقبل النسخة الجديدة عبر حارس توازن الأقواس الموجود في ProjectWorker.
        final candidateList = List<ProjectFile>.of(current)..[idx] = match;
        final guarded = ProjectWorker.guard(current, candidateList, onLog);
        final finalFile = guarded[idx];
        if (finalFile.text == orig.text) {
          onLog('    ⚠ أُبقي على النسخة السابقة لـ $path (حارس الجودة أو عدم تغيير).');
          continue;
        }
        current = guarded;
        updated.add(path);
        onLog('    ✔ تم تفعيل $path بنجاح.');
      } catch (e) {
        onLog('    ⚠ تعذّر تفعيل $path (سيكمل البناء بالنسخة الحالية): $e');
      }
    }

    return HydrationResult(files: current, found: targets, updated: updated);
  }
}
