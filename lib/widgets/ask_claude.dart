import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/errors.dart';
import '../providers/factory_controller.dart';
import '../providers/projects_controller.dart';
import '../providers/settings_controller.dart';
import '../services/engineer_pack.dart';
import '../services/file_exporter.dart';

/// يجهّز «حزمة المهندس» (تقرير + سجل + المشروع المعني فقط، بلا مفاتيح) ويفتح المشاركة لإرسالها لـ Claude.
/// [onlyIds]: المشروع المعني (وإلا يُختار الشغال الآن). [note]: شرح المشكلة يُضاف داخل الحزمة (PROBLEM.txt).
Future<void> askClaudeWithPack(BuildContext context, {Set<String>? onlyIds, String? note}) async {
  final messenger = ScaffoldMessenger.of(context);
  final settings = context.read<SettingsController>().settings;
  final factory = context.read<FactoryController>();
  final projects = context.read<ProjectsController>();
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('اسأل Claude'),
      content: const Text(
        'سأجهّز لك ملف engineer_pack.zip بحالة المصنع وسجل الأخطاء والمشروع المعني فقط.\n\n'
        'الملف لا يصل لـ Claude تلقائياً. بعد التجهيز:\n'
        '1) اختر تطبيق Claude من قائمة المشاركة، أو احفظه.\n'
        '2) افتح محادثة المصنع مع Claude (نفس المحادثة القديمة).\n'
        '3) اضغط + ثم أرفق الملف (تجده أيضاً في Download/AppFactory).\n'
        '4) اكتب سطراً يشرح المشكلة وأرسل.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('جهّز الملف')),
      ],
    ),
  );
  if (go != true) return;
  try {
    final bytes = await EngineerPack.build(
      settings: settings,
      factory: factory,
      projects: projects,
      onlyIds: onlyIds,
      problemNote: note,
    );
    await FileExporter.shareFile('engineer_pack.zip', bytes);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('تعذّر تجهيز الحزمة: ${friendlyError(e)}')));
  }
}
