import 'package:attendance_manager/services/login_store.dart';
import 'package:attendance_manager/services/device_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DeviceStorage storage;
  late int now;
  late LoginStore store;

  SavedLogin login(String name,
          {String token = 't', bool isAdmin = false, int? expiresAtMs}) =>
      SavedLogin(
          name: name,
          token: token,
          isAdmin: isAdmin,
          expiresAtMs: expiresAtMs ?? now + 1000);

  setUp(() {
    storage = DeviceStorage();
    now = 1000000;
    store = LoginStore(storage, nowMs: () => now);
  });

  test('保存したログインを、そのまま読み戻せる', () {
    store.save(login('八木', token: 'abc', isAdmin: true, expiresAtMs: now + 5000));

    final SavedLogin? loaded = store.load();
    expect(loaded?.name, '八木');
    expect(loaded?.token, 'abc');
    expect(loaded?.isAdmin, isTrue);
    expect(loaded?.expiresAtMs, now + 5000);
  });

  test('何も保存していなければ null', () {
    expect(store.load(), isNull);
  });

  test('あとから保存した人が残る（最後にログインした人）', () {
    store.save(login('八木'));
    store.save(login('大滝'));
    store.save(login('八木'));

    expect(store.load()?.name, '八木');
  });

  test('期限が切れたら null になり、保存も消える', () {
    store.save(login('八木', expiresAtMs: now + 1000));

    now += 999;
    expect(store.load()?.name, '八木');

    now += 1;
    expect(store.load(), isNull);

    // 一度期限切れを見たら、時計が戻っても復活しない。
    now -= 10;
    expect(store.load(), isNull);
  });

  test('壊れた保存値は null（例外にしない）', () {
    storage.write(LoginStore.storageKey, 'not json');
    expect(store.load(), isNull);

    storage.write(LoginStore.storageKey, '{"name":"八木"}');
    expect(store.load(), isNull);

    storage.write(LoginStore.storageKey, '[1,2,3]');
    expect(store.load(), isNull);
  });

  test('名前やトークンが空の保存値は使わない', () {
    store.save(login('', token: 't'));
    expect(store.load(), isNull);

    store.save(login('八木', token: ''));
    expect(store.load(), isNull);
  });

  test('clear で消える', () {
    store.save(login('八木'));
    store.clear();
    expect(store.load(), isNull);
  });
}
