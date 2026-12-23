import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_app_factory/services/failure_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  group('FailureAnalyzer: أخطاء بيئة الكمبيوتر لا تُنسب لحساب GitHub', () {
    test('وضع المطور', () {
      final r = FailureAnalyzer.analyze('⛔[Windows] ويندوز يطلب تفعيل «وضع المطور» (Developer Mode) على الكمبيوتر');
      expect(r.infra, isTrue);
      expect(r.title.contains('GitHub'), isFalse);
    });

    test('قفل ملفات فلاتر بواسطة برنامج آخر', () {
      final r = FailureAnalyzer.analyze('PathAccessException: Cannot delete file, errno = 32');
      expect(r.infra, isTrue);
      expect(r.title.contains('GitHub'), isFalse);
    });

    test('مشكلة حساب GitHub الحقيقية تبقى كما هي', () {
      final r = FailureAnalyzer.analyze('HTTP 403 Bad credentials');
      expect(r.infra, isTrue);
      expect(r.title.contains('GitHub'), isTrue);
    });

    test('خطأ كود عادي ليس infra', () {
      final r = FailureAnalyzer.analyze("lib/main.dart:10: Error: The method 'foo' isn't defined for the class 'Bar'.");
      expect(r.infra, isFalse);
      expect(r.category, 'dart');
    });
  });

  group('FailureAnalyzer: تحذيرات المصنع لا تضلّل التصنيف', () {
    test('تحذير WEB_COMPAT_WARN لا يجعل خطأ كود عادياً «غير متوافق مع الويب»', () {
      final r = FailureAnalyzer.analyze(
        '::warning::WEB_COMPAT_WARN: Found direct dart:io import(s) in lib/:\n'
        "lib/main.dart:10: Error: The method 'foo' isn't defined for the class 'Bar'.",
      );
      expect(r.title.contains('Flutter Web'), isFalse);
      expect(r.category, 'dart');
    });

    test('تحذير WINDOWS_COMPAT_WARN لا يجعل الفشل «تجميع حزمة C++»', () {
      final r = FailureAnalyzer.analyze(
        '::warning::WINDOWS_COMPAT_WARN: pubspec.yaml contains Android/mobile-only plugin(s)\n'
        "lib/main.dart:3: Error: Undefined name 'xyz'.",
      );
      expect(r.title.contains('C++'), isFalse);
    });

    test('الخطأ الحقيقي لـ dart:io على الويب يُصنَّف صحيحاً', () {
      final r = FailureAnalyzer.analyze("Error: Dart library 'dart:io' is not available on this platform.");
      expect(r.title.contains('Flutter Web'), isTrue);
    });

    test('خطأ CMake الحقيقي يُصنَّف صحيحاً', () {
      final r = FailureAnalyzer.analyze('CMake Error at flutter/ephemeral/.plugin_symlinks/foo/windows/CMakeLists.txt:12');
      expect(r.title.contains('C++'), isTrue);
    });
  });
}
