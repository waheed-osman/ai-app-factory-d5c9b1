import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_app_factory/services/worker_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  test('checkOutput rejects malformed PATCH without FIND/REPLACE blocks', () {
    const raw = '### PATCH: test/app_logic_test.dart\njust some invalid explanation';
    expect(ProjectWorker.checkOutput(raw), isNotNull);
  });

  test('checkOutput accepts valid PATCH with FIND/REPLACE blocks', () {
    const raw = '''
### PATCH: test/app_logic_test.dart
<<<<<<< FIND
import 'package:roznama_plus/models/shopping_item.dart';
=======
import 'package:roznama_plus/models/shopping_item.dart';
>>>>>>> REPLACE
''';
    expect(ProjectWorker.checkOutput(raw), isNull);
  });

  test('checkOutput accepts FILE and DELETE responses', () {
    expect(ProjectWorker.checkOutput('### FILE: lib/a.dart\nvoid f() {}'), isNull);
    expect(ProjectWorker.checkOutput('### DELETE: lib/old.dart'), isNull);
  });
}
