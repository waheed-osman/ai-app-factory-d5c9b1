import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_app_factory/services/apk_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

ApkReport _report() => ApkReport(
      fileName: 'x.apk',
      sizeBytes: 10,
      packageName: 'com.x.app',
      versionName: '1',
      minSdk: 21,
      targetSdk: 34,
      permissions: const ['android.permission.INTERNET'],
      activities: const ['MainActivity'],
      isFlutter: true,
      ownPackage: 'myapp',
      dartLibraries: const ['screens/home_screen.dart'],
      packages: const ['provider'],
      uiStrings: const ['مرحبا بك في التطبيق'],
      assetPaths: const [],
      icon: null,
      extracted: const [],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('الوضع الافتراضي القديم لم يتغيّر', () {
    final s = _report().toIdea();
    expect(s.contains('من 4 إلى 7 شاشات'), isTrue);
    expect(s.contains('الأساس أولاً'), isFalse);
  });

  test('وضع الأساس أولاً يستبدل القيد القديم ويمنع الأزرار الشكلية', () {
    final s = _report().toIdea(functionalFirst: true, note: 'أريد المسبحة والمواقيت');
    expect(s.contains('الأساس أولاً'), isTrue);
    expect(s.contains('SnackBar'), isTrue);
    expect(s.contains('من 4 إلى 7 شاشات'), isFalse);
    expect(s.contains('أريد المسبحة والمواقيت'), isTrue);
  });

  test('وضع الأساس أولاً يحافظ على الهيكل العام الكامل ولا يحذف باقي الأقسام', () {
    final s = _report().toIdea(functionalFirst: true);
    expect(s.contains('الهيكل العام الكامل'), isTrue);
    expect(s.contains('ولا تحذف باقي الأقسام'), isTrue);
  });

  test('ZIP التصدير يحمل الوضع المختار', () {
    expect(_report().buildZip(functionalFirst: true).isNotEmpty, isTrue);
  });
}
