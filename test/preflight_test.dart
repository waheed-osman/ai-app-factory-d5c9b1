import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_app_factory/models/app_settings.dart';
import 'package:ai_app_factory/models/build_models.dart';
import 'package:ai_app_factory/services/preflight.dart';
import 'package:flutter_test/flutter_test.dart';

List<String> _blocks(AppSettings s, BuildTarget t, {String source = 'upload'}) =>
    Preflight.messages(Preflight.check(s, t, source: source), PreflightLevel.block);
List<String> _warns(AppSettings s, BuildTarget t, {String source = 'upload'}) =>
    Preflight.messages(Preflight.check(s, t, source: source), PreflightLevel.warn);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  const empty = AppSettings();
  const gh = AppSettings(githubToken: 'ghp_abc123');

  group('Preflight: مكان البناء', () {
    test('بلا أي مزوّد: توقف', () {
      expect(_blocks(empty, BuildTarget.apk), isNotEmpty);
    });

    test('توكن GitHub يكفي لـ APK', () {
      expect(_blocks(gh, BuildTarget.apk), isEmpty);
    });

    test('ZIP فقط لا يفحص شيئاً', () {
      expect(Preflight.check(empty, BuildTarget.zip), isEmpty);
    });

    test('GitHub مستبعد من المسموح: توقف', () {
      final s = gh.copyWith(allowedBuilders: 'pc');
      expect(_blocks(s, BuildTarget.apk), isNotEmpty);
    });

    test('ويندوز مع GitLab فقط: توقف، ومع GitHub: لا', () {
      const gl = AppSettings(gitlabToken: 'glpat-x');
      expect(_blocks(gl, BuildTarget.windows), isNotEmpty);
      expect(_blocks(gh, BuildTarget.windows), isEmpty);
    });
  });

  group('Preflight: الذكاء الاصطناعي', () {
    test('من فكرة بلا مفتاح: توقف', () {
      expect(_blocks(gh, BuildTarget.apk, source: 'idea'), isNotEmpty);
    });

    test('من فكرة مع مفتاح Anthropic: لا توقف', () {
      final s = gh.copyWith(anthropicKey: 'sk-x');
      expect(_blocks(s, BuildTarget.apk, source: 'idea'), isEmpty);
    });

    test('مشروع جاهز بلا مفتاح: تحذير لا توقف', () {
      expect(_blocks(gh, BuildTarget.apk), isEmpty);
      expect(_warns(gh, BuildTarget.apk), isNotEmpty);
    });
  });

  group('Preflight: تحذيرات', () {
    test('عنوان المعمل بلا http', () {
      final s = gh.copyWith(pcUrl: '100.1.2.3:8765', pcToken: 't');
      expect(_warns(s, BuildTarget.apk).any((m) => m.contains('http://')), isTrue);
    });

    test('توكن GitHub فيه مسافات', () {
      final s = gh.copyWith(githubToken: 'ghp_a ghp_b');
      expect(_warns(s, BuildTarget.apk).any((m) => m.contains('مسافات')), isTrue);
    });

    test('تحذير التوقيع عند البناء على الكمبيوتر أولاً مع وجود GitHub', () {
      final s = gh.copyWith(pcUrl: 'http://100.1.2.3:8765', pcToken: 't', anthropicKey: 'k');
      expect(_warns(s, BuildTarget.apk).any((m) => m.contains('مفتاح مختلف')), isTrue);
      // ولا يظهر لهدف الويب.
      expect(_warns(s, BuildTarget.web).any((m) => m.contains('مفتاح مختلف')), isFalse);
    });
  });
}
