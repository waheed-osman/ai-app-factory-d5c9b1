import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:ai_app_factory/services/aab_inspector.dart';
import 'package:ai_app_factory/services/aistudio_import.dart';
import 'package:ai_app_factory/services/factory_manual.dart';
import 'package:ai_app_factory/services/workflow_templates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  group('رقم الإصدار', () {
    test('pubspec.yaml يطابق دليل المصنع وأول سطر في سجل التغييرات', () {
      final pub = File('pubspec.yaml').readAsStringSync();
      final m = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+(\d+)', multiLine: true).firstMatch(pub);
      expect(m, isNotNull);
      expect(FactoryManual.version, m!.group(1));
      expect(FactoryManual.changelog.first.$1, FactoryManual.version);
    });
  });

  group('WorkflowTemplates: ويندوز والويب', () {
    test('قالب ويندوز يسكت خطأ coroutine على مترجم Visual Studio الجديد', () {
      final y = WorkflowTemplates.windows(projectName: 'demo_app');
      expect(y.contains('windows-latest'), isTrue);
      expect(y.contains('CL: /D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS'), isTrue);
      expect(y.contains('__PROJECT_NAME__'), isFalse);
    });

    test('workflow ويندوز الخاص بمستودع المصنع فيه نفس الإصلاح', () {
      final y = File('.github/workflows/build_windows.yml').readAsStringSync();
      expect(y.contains('CL: /D_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS'), isTrue);
    });

    test('الويب بلا Pages يستعمل base-href الجذر', () {
      final y = WorkflowTemplates.web(projectName: 'demo_app', repoName: 'demo-app-abc123', publishPages: false);
      expect(y.contains('--base-href "/"'), isTrue);
      expect(y.contains('/demo-app-abc123/'), isFalse);
    });
  });

  group('AiStudioImporter.addRetentionDays', () {
    const wf = '''
jobs:
  b:
    steps:
      - uses: actions/upload-artifact@v4
        with:
          name: apk
          path: a.apk
''';

    test('يضيف retention-days: 1 لخطوة الرفع', () {
      final out = AiStudioImporter.addRetentionDays(wf);
      expect(out.contains('retention-days: 1'), isTrue);
    });

    test('تطبيقه مرتين لا يكرر السطر', () {
      final once = AiStudioImporter.addRetentionDays(wf);
      final twice = AiStudioImporter.addRetentionDays(once);
      expect(twice, once);
    });

    test('لا يغيّر خطوة فيها retention-days أصلاً', () {
      const mine = '''
jobs:
  b:
    steps:
      - uses: actions/upload-artifact@v4
        with:
          name: apk
          retention-days: 7
''';
      expect(AiStudioImporter.addRetentionDays(mine), mine);
    });

    test('نص بلا upload-artifact يبقى كما هو', () {
      const plain = 'name: x\non: push\n';
      expect(AiStudioImporter.addRetentionDays(plain), plain);
    });
  });

  group('AabInspector', () {
    test('ملف تالف لا يرمي استثناء ويُرفض', () {
      final r = AabInspector.inspect(Uint8List.fromList([1, 2, 3, 4]));
      expect(r.allOk, isFalse);
      expect(r.checks, isNotEmpty);
    });
  });

  group('متطلبات Google Play', () {
    test('AAB يفرض targetSdk 36 قبل البناء، وAPK العادي لا', () {
      final aab = WorkflowTemplates.apk(projectName: 'demo_app', aab: true);
      expect(aab.contains('targetSdk raised to 36'), isTrue);
      expect(aab.indexOf('Ensure targetSdk 36') < aab.indexOf('flutter build appbundle'), isTrue);
      final apk = WorkflowTemplates.apk(projectName: 'demo_app');
      expect(apk.contains('Ensure targetSdk 36'), isFalse);
    });

    test('GitLab يشتق نفس خطوة targetSdk من قالب AAB', () {
      final y = WorkflowTemplates.gitlabApk(projectName: 'demo_app', aab: true);
      expect(y.contains('targetSdk raised to 36'), isTrue);
    });

    Uint8List elf(int align) {
      final b = Uint8List(64 + 56);
      b[0] = 0x7f;
      b[1] = 0x45;
      b[2] = 0x4c;
      b[3] = 0x46;
      b[4] = 2; // ELF64
      b[32] = 64; // e_phoff
      b[54] = 56; // e_phentsize
      b[56] = 1; // e_phnum
      b[64] = 1; // p_type = PT_LOAD
      b[64 + 48] = align & 0xff;
      b[64 + 49] = (align >> 8) & 0xff;
      b[64 + 50] = (align >> 16) & 0xff;
      return b;
    }

    test('محاذاة 16 KB: 16384 سليمة و4096 مرفوضة وغير ELF مجهول', () {
      expect(AabInspector.elf16kAligned(elf(16384)), isTrue);
      expect(AabInspector.elf16kAligned(elf(4096)), isFalse);
      expect(AabInspector.elf16kAligned(Uint8List.fromList(List.filled(100, 7))), isNull);
    });
  });
}
