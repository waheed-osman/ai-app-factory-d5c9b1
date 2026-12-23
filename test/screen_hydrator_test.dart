import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_app_factory/models/project_file.dart';
import 'package:ai_app_factory/services/screen_hydrator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('findIncomplete detects screens with stub SnackBar or placeholder text', () {
    final files = [
      ProjectFile.text(
        'lib/screens/islamic_screen.dart',
        "onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('جاري فتح: صفحات المصحف')));",
      ),
      ProjectFile.text(
        'lib/screens/real_screen.dart',
        "class RealScreen extends StatelessWidget { Widget build(c) => Text('OK'); }",
      ),
      ProjectFile.text(
        'lib/pages/tools_page.dart',
        "ElevatedButton(onPressed: () {}, child: Text('Tool'));",
      ),
    ];

    final found = ScreenHydrator.findIncomplete(files);
    expect(found, contains('lib/screens/islamic_screen.dart'));
    expect(found, contains('lib/pages/tools_page.dart'));
    expect(found, isNot(contains('lib/screens/real_screen.dart')));
  });
}
