import 'dart:typed_data';

import '../core/errors.dart';
import '../models/app_settings.dart';
import '../models/project_file.dart';
import '../models/project_meta.dart';
import '../providers/factory_controller.dart';
import '../providers/projects_controller.dart';
import 'project_packager.dart';
import 'quota_ledger.dart';

/// «حزمة المهندس»: ملف ZIP واحد فيه كل ما يلزم لفحص المصنع ومشاريعه (بدون أي مفاتيح أو توكنات).
class EngineerPack {
  EngineerPack._();

  static String _d(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toLocal().toString().substring(0, 19);

  static String _safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_\-؀-ۿ]+'), '_');

  static String report(AppSettings s, FactoryController f, List<ProjectMeta> projects) {
    final b = StringBuffer()
      ..writeln('=== حزمة المهندس — مصنع التطبيقات ===')
      ..writeln('وقت الإنشاء: ${DateTime.now().toLocal().toString().substring(0, 19)}')
      ..writeln()
      ..writeln('## الإعدادات (دون مفاتيح)')
      ..writeln('GitHub: ${s.githubReady ? 'مُعدّ (${s.githubTokens.length} حساب)' : 'غير مُعدّ'}')
      ..writeln('GitLab: ${s.gitlabReady ? 'مُعدّ' : 'غير مُعدّ'} — أولوية GitLab: ${s.preferGitLab}')
      ..writeln('CircleCI: ${s.circleReady ? 'مُعدّ' : 'غير مُعدّ'}')
      ..writeln('Netlify: ${s.netlifyReady ? 'مُعدّ' : 'غير مُعدّ'}')
      ..writeln('أدوات الذكاء الاصطناعي: ${s.profiles.length}')
      ..writeln();
    for (final p in s.profiles) {
      b.writeln('- ${p.name} / ${p.model} (${p.enabled ? 'مفعّلة' : 'معطّلة'})');
    }
    b
      ..writeln()
      ..writeln('## المزوّدون (المراقب)');
    final led = QuotaLedger.instance;
    b.writeln('المزوّدون المسموحون: ${s.allowedBuildersLabel}');
    for (final id in [for (final t in s.githubTokens) if (s.builderAllowed('github')) QuotaLedger.githubKey(t)] +
        [if (s.builderAllowed('gitlab')) 'gitlab', if (s.builderAllowed('circleci')) 'circleci', if (s.builderAllowed('pc')) 'pc', if (s.builderAllowed('codemagic')) 'codemagic']) {
      b.writeln('- $id: ${led.blockedReason(id) ?? 'متاح'} — استهلاك الشهر ${led.minutesThisMonth(id).toStringAsFixed(0)} د');
    }
    b
      ..writeln()
      ..writeln('## آخر أحداث المراقب');
    for (final e in led.events.take(40)) {
      b.writeln('[${_d(e.t)}] ${e.provider}: ${e.kind} — ${e.reason}${e.minutes > 0 ? ' (${e.minutes.toStringAsFixed(1)}د)' : ''}');
    }
    b
      ..writeln()
      ..writeln('## ${ErrorJournal.report()}')
      ..writeln('## المشاريع (${projects.length})');
    for (final m in projects) {
      b.writeln('- ${m.name} [${m.sourceLabel}] ${m.statusLabel} — ${m.fileCount} ملف، ${(m.totalBytes / 1024).toStringAsFixed(0)}KB'
          '${m.repoFullName != null ? ' — ${m.repoFullName}' : ''}${m.idea != null ? '\n    الفكرة: ${m.idea}' : ''}');
    }
    b
      ..writeln()
      ..writeln('## حالة المصنع الآن: ${f.stageMessage} — المشروع: ${f.projectName}')
      ..writeln('خطأ حالي: ${f.error ?? 'لا يوجد'}')
      ..writeln()
      ..writeln('## سجل آخر عملية (حتى 400 سطر)');
    final logs = f.logs;
    for (final l in logs.skip(logs.length > 400 ? logs.length - 400 : 0)) {
      b.writeln(l);
    }
    b
      ..writeln()
      ..writeln('## سجل أحداث البناء السابقة');
    for (final h in f.history.take(30)) {
      b.writeln('- ${h.name}: ${h.success ? 'نجح' : 'فشل'}${h.error != null ? ' — ${h.error}' : ''}');
    }
    return b.toString();
  }

  /// سقف حجم محتوى المشاريع داخل الحزمة (قبل الضغط). المحادثة ترفض الملفات الكبيرة (كانت الحزمة 45 ميجا).
  static const int _totalBudget = 8 * 1024 * 1024;

  /// سقف كل مشروع، وسقف كل ملف نصي.
  static const int _perProjectBudget = 2 * 1024 * 1024;
  static const int _perFileMax = 150 * 1024;

  /// الحجم الأقصى المقبول للحزمة النهائية؛ فوقه نُعيد البناء بلا مشاريع (تقرير + قائمة ملفات).
  static const int maxPackBytes = 18 * 1024 * 1024;

  static const List<String> _skipDirs = [
    'node_modules/', 'build/', '.dart_tool/', '.git/', '.gradle/', 'dist/', '.next/',
    'Pods/', '.idea/', 'coverage/', 'android/app/build/', 'ios/build/',
  ];

  static bool _skipPath(String path) {
    final p = '/${path.replaceAll('\\', '/')}';
    for (final d in _skipDirs) {
      if (p.contains('/$d')) return true;
    }
    return false;
  }

  /// يبني الحزمة: REPORT.txt + projects/<اسم>/... (نصوص فقط وبميزانية حجم) + قائمة بكل الملفات المستبعدة.
  static Future<Uint8List> build({
    required AppSettings settings,
    required FactoryController factory,
    required ProjectsController projects,
    Set<String>? onlyIds,
    bool allProjects = false,
    String? problemNote,
  }) async {
    final metas = projects.items;
    // الافتراضي: المشروع المعني بالمشكلة فقط (الشغال الآن بالاسم، وإلا الأحدث تعديلاً). التقرير والسجل يغطيان الباقي.
    if (onlyIds == null && !allProjects && metas.isNotEmpty) {
      final byName = metas.where((m) => m.name == factory.projectName).toList();
      final pick = byName.isNotEmpty ? byName : ([...metas]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt))).take(1).toList();
      onlyIds = {for (final m in pick) m.id};
    }
    final bytes = await _assemble(settings, factory, projects, metas, onlyIds, _totalBudget, problemNote);
    if (bytes.length <= maxPackBytes) return bytes;
    // احتياط أخير: لو ظل كبيراً نُرسل التقرير وقوائم الملفات فقط.
    return _assemble(settings, factory, projects, metas, onlyIds, 0, problemNote);
  }

  static Future<Uint8List> _assemble(
    AppSettings settings,
    FactoryController factory,
    ProjectsController projects,
    List<ProjectMeta> metas,
    Set<String>? onlyIds,
    int budget,
    String? problemNote,
  ) async {
    final out = <ProjectFile>[];
    final manifest = StringBuffer()
      ..writeln('=== قائمة المشاريع داخل الحزمة ===')
      ..writeln('الميزانية الكلية للمحتوى: ${(budget / 1024).round()}KB (نصوص فقط؛ الصور والملفات الثنائية والمجلدات الناتجة مستبعدة).')
      ..writeln();
    var used = 0;
    // الأحدث تعديلاً أولاً: هو الأرجح أن تكون فيه المشكلة.
    final ordered = [...metas]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    for (final m in ordered) {
      if (onlyIds != null && !onlyIds.contains(m.id)) continue;
      final dir = 'projects/${_safe(m.name)}_${m.id.length > 6 ? m.id.substring(0, 6) : m.id}';
      try {
        final files = await projects.loadFiles(m.id);
        var inProject = 0;
        var added = 0;
        final skipped = <String>[];
        for (final f in files) {
          final okType = !_skipPath(f.path) && f.size <= _perFileMax && f.isEditableText;
          final fits = used + f.size <= budget && inProject + f.size <= _perProjectBudget;
          if (okType && fits) {
            out.add(ProjectFile('$dir/${f.path}', f.bytes));
            used += f.size;
            inProject += f.size;
            added++;
          } else {
            skipped.add('${f.path} (${(f.size / 1024).toStringAsFixed(0)}KB)');
          }
        }
        manifest.writeln('- ${m.name}: أُدرج $added ملف من ${files.length}${skipped.isEmpty ? '' : '، المستبعد ${skipped.length}'}');
        if (skipped.isNotEmpty) {
          for (final s in skipped.take(80)) {
            manifest.writeln('    · $s');
          }
          if (skipped.length > 80) manifest.writeln('    · … و${skipped.length - 80} ملف آخر');
        }
      } catch (e) {
        manifest.writeln('- ${m.name}: تعذّر تحميل الملفات: $e');
      }
    }
    out.insert(0, ProjectFile.text('REPORT.txt', report(settings, factory, metas)));
    out.insert(1, ProjectFile.text('MANIFEST.txt', manifest.toString()));
    if (problemNote != null && problemNote.trim().isNotEmpty) out.insert(0, ProjectFile.text('PROBLEM.txt', problemNote));
    return ProjectPackager.zip(out);
  }
}
