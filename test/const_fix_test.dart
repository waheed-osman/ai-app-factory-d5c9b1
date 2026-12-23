import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_app_factory/models/project_file.dart';
import 'package:ai_app_factory/services/compat_gate.dart';
import 'package:ai_app_factory/services/failure_analyzer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('FailureAnalyzer diagnoses const_with_non_constant_argument specifically', () {
    const log = "error • Arguments of a constant creation must be constant expressions. • lib/screens/culture_screen.dart:176:49 • const_with_non_constant_argument";
    final info = FailureAnalyzer.analyze(log);
    expect(info.title, contains('const'));
    expect(info.advice, contains('const'));
  });

  test('Modernizer strips const on single lines containing runtime expressions', () {
    final files = [
      ProjectFile.text(
        'lib/screens/sample.dart',
        'final w = const Container(color: Colors.red.withValues(alpha: 0.5));\nfinal ok = const SizedBox(height: 8);',
      ),
    ];
    final (out, changed) = Modernizer.apply(files);
    final code = out.first.text;
    expect(changed, contains('lib/screens/sample.dart'));
    expect(code, contains('final w = Container(color: Colors.red.withValues(alpha: 0.5));'));
    expect(code, contains('final ok = const SizedBox(height: 8);'));
  });
}
