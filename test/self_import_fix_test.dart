import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_app_factory/models/project_file.dart';
import 'package:ai_app_factory/services/compat_gate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('Modernizer fixes misspelled self-package imports when target exists in lib/', () {
    final files = [
      ProjectFile.text('pubspec.yaml', '''
name: roznama_plus
dependencies:
  flutter:
    sdk: flutter
'''),
      ProjectFile.text('lib/models/shopping_item.dart', 'class ShoppingItem {}'),
      ProjectFile.text(
        'test/app_logic_test.dart',
        "import 'package:rozmana_plus/models/shopping_item.dart';\nvoid main() {}",
      ),
    ];

    final (out, changed) = Modernizer.apply(files);
    final testFile = out.firstWhere((f) => f.path == 'test/app_logic_test.dart');
    expect(changed, contains('test/app_logic_test.dart'));
    expect(testFile.text, contains("import 'package:roznama_plus/models/shopping_item.dart';"));
  });

  test('Modernizer does not rewrite undeclared external packages missing from lib/', () {
    final files = [
      ProjectFile.text('pubspec.yaml', 'name: roznama_plus\n'),
      ProjectFile.text('lib/main.dart', "import 'package:some_missing_pkg/foo.dart';"),
    ];

    final (out, changed) = Modernizer.apply(files);
    final mainFile = out.firstWhere((f) => f.path == 'lib/main.dart');
    expect(changed, isNot(contains('lib/main.dart')));
    expect(mainFile.text, contains("import 'package:some_missing_pkg/foo.dart';"));
  });
}
