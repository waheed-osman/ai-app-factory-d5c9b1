import '../models/app_settings.dart';
import '../models/build_models.dart';

/// مستوى مشكلة الفحص: «توقف» تمنع البدء (لا فائدة من بناء سيفشل حتماً)، و«تحذير» تُسجَّل فقط.
enum PreflightLevel { block, warn }

class PreflightIssue {
  const PreflightIssue(this.level, this.message);

  final PreflightLevel level;
  final String message;
}

/// فحص سريع قبل بدء أي بناء: يكتشف من الإعدادات فقط ما سيفشل حتماً، فيوقف بدري برسالة واضحة
/// بدل أن ينتظر المستخدم دقائق ثم يفشل. دالة نقية (بلا شبكة) فيسهل اختبارها.
class Preflight {
  Preflight._();

  /// [source]: 'idea' (من فكرة، يحتاج ذكاءً اصطناعياً) أو غيره (مشروع جاهز).
  static List<PreflightIssue> check(AppSettings s, BuildTarget target, {String source = 'upload'}) {
    final out = <PreflightIssue>[];
    // «ZIP فقط» لا بناء فيه ولا رفع.
    if (target.isZipOnly) return out;

    void block(String m) => out.add(PreflightIssue(PreflightLevel.block, m));
    void warn(String m) => out.add(PreflightIssue(PreflightLevel.warn, m));

    final pc = s.builderAllowed('pc') && s.pcReady;
    final github = s.builderAllowed('github') && s.githubReady;
    final gitlab = s.builderAllowed('gitlab') && s.gitlabReady;
    final circle = s.builderAllowed('circleci') && s.circleReady && s.githubReady;
    final codemagic = s.builderAllowed('codemagic') && s.cmReady;

    if (!(pc || github || gitlab || circle || codemagic)) {
      block('لا يوجد مزوّد بناء مسموح ومضبوط. المسموح الآن: ${s.allowedBuildersLabel}. '
          'أضف توكن GitHub في الإعدادات (الأسهل والمجاني)، أو اربط معمل الكمبيوتر أو Codemagic، '
          'أو غيّر «مزوّدو البناء المسموحون»، أو اختر «مشروع ZIP فقط».');
    } else if (target.hasWindows && !(pc || github)) {
      block('بناء ويندوز يحتاج معمل الكمبيوتر أو GitHub، وكلاهما غير جاهز. أضف توكن GitHub في الإعدادات.');
    }

    if (source == 'idea' && !s.llmReady) {
      block('لا يوجد مفتاح ذكاء اصطناعي. أضف مفتاح Gemini المجاني أو Claude في الإعدادات حتى أكتب كود التطبيق من فكرتك.');
    } else if (source != 'idea' && s.autoFix && !s.llmReady) {
      warn('لا يوجد مفتاح ذكاء اصطناعي، فلن يُصلَح أي خطأ بناء تلقائياً. أضف مفتاحاً في الإعدادات لو أردت الإصلاح الذاتي.');
    }

    if (s.githubToken.trim().isNotEmpty && RegExp(r'\s').hasMatch(s.githubToken.trim())) {
      warn('توكن GitHub يحتوي مسافات أو أسطراً. الصق توكناً واحداً فقط (الباقي في خانة التوكنات الإضافية).');
    }

    final url = s.pcUrl.trim();
    if (url.isNotEmpty && !RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) {
      warn('عنوان معمل الكمبيوتر يجب أن يبدأ بـ http:// (مثل http://100.x.y.z:8765).');
    }

    if (target.hasApk && pc && s.pcFirst && github) {
      warn('سيُبنى على معمل الكمبيوتر أولاً. ملفاته قد تُوقَّع بمفتاح مختلف عن نسخ GitHub، '
          'فإن رفض أندرويد تحديث تطبيق ثُبّت سابقاً من GitHub فابنِه على GitHub.');
    }

    return out;
  }

  /// أسطر الرسائل حسب المستوى.
  static List<String> messages(List<PreflightIssue> issues, PreflightLevel level) =>
      issues.where((i) => i.level == level).map((i) => i.message).toList();
}
