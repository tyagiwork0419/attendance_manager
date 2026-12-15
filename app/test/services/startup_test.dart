import 'dart:async';

import 'package:attendance_manager/services/startup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('最初の読み込みが終わったら呼ぶ', () async {
    final Completer<void> first = Completer<void>();
    int calls = 0;
    runAfterFirstLoad(first.future, () => calls++,
        timeout: const Duration(seconds: 5));

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, 0);

    first.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, 1);
  });

  test('最初の読み込みが失敗しても呼ぶ', () async {
    final Completer<void> first = Completer<void>();
    int calls = 0;
    runAfterFirstLoad(first.future, () => calls++,
        timeout: const Duration(seconds: 5));

    first.completeError(StateError('failed'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, 1);
  });

  test('遅れすぎたら待たずに呼ぶ', () async {
    final Completer<void> first = Completer<void>();
    int calls = 0;
    runAfterFirstLoad(first.future, () => calls++,
        timeout: const Duration(milliseconds: 30));

    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(calls, 1);
  });

  test('二度は呼ばない（終わったあとにタイムアウトが来ても、遅れて終わっても）', () async {
    final Completer<void> done = Completer<void>();
    int calls = 0;
    runAfterFirstLoad(done.future, () => calls++,
        timeout: const Duration(milliseconds: 30));
    done.complete();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(calls, 1);

    final Completer<void> late = Completer<void>();
    int lateCalls = 0;
    runAfterFirstLoad(late.future, () => lateCalls++,
        timeout: const Duration(milliseconds: 20));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    late.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(lateCalls, 1);
  });
}
