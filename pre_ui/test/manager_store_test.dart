import 'package:flutter_test/flutter_test.dart';
import 'package:pre_ui/core/storage/app_preferences.dart';
import 'package:pre_ui/core/storage/manager_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('分栏比例可以写入并同步读回', () async {
    SharedPreferences.setMockInitialValues({});
    await AppPreferences.instance.init();

    expect(ManagerStore.instance.readSplitRatioSync(), isNull);

    await ManagerStore.instance.saveSplitRatio(0.62);

    expect(ManagerStore.instance.readSplitRatioSync(), 0.62);
  });
}
