import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sagittarix_core/toys.dart';

class _FakeHub extends ToyHub {
  _FakeHub() : super(ToyHost(clientName: 'test', settings: _settings));

  final levels = <double>[];

  static ToySettings _settings() => const ToySettings(
    devicesEnabled: true,
    deviceBackend: 'intiface',
    deviceMaxPower: 100,
    lovenseAddress: '',
    lovenseAutoConnect: false,
    toyPrefs: {},
  );

  @override
  String get label => 'Fake';
  @override
  bool get connected => true;
  @override
  String get status => 'Connected';
  @override
  String? get error => null;
  @override
  bool get scanning => false;
  @override
  List<ToyInfo> get toys => const [];
  @override
  Future<void> connect(String address) async {}
  @override
  void scan() {}
  @override
  void vibrate(double value) => levels.add(value);
  @override
  void stopAll() => levels.add(0);
  @override
  Future<void> disconnect() async {}
}

const _script =
    '{"actions":[{"at":1000,"pos":0},{"at":0,"pos":0},'
    '{"at":1500,"pos":100},{"at":3000,"pos":100}]}';

void main() {
  test('a script turns stroke speed into strength', () {
    final script = Funscript.parse(_script)!;
    expect(script.times, [0, 1000, 1500, 3000]);
    expect(script.levelAt(500), 0); // standing still
    expect(script.levelAt(1200), 0.5); // 100 units in 0.5 s = 200 per second
    expect(script.levelAt(5000), 0); // after the end
    expect(Funscript.parse('{"actions":[{"at":0,"pos":0}]}'), isNull);
  });

  test('the script next to a video is found and cached', () async {
    final dir = await Directory.systemTemp.createTemp('funscript');
    addTearDown(() => dir.delete(recursive: true));
    await File('${dir.path}/clip.funscript').writeAsString(_script);
    final script = await Funscript.forVideo('${dir.path}/clip.mp4');
    expect(script?.times.length, 4);
    expect(await Funscript.forVideo('${dir.path}/other.mp4'), isNull);
  });

  testWidgets('the driver follows the video within the power cap', (
    tester,
  ) async {
    final hub = _FakeHub();
    var playing = true;
    final driver = FunscriptDriver(
      script: Funscript.parse(_script)!,
      position: () => const Duration(milliseconds: 1100),
      playing: () => playing,
      hub: () => hub,
      cap: () => .6,
    );
    driver.start();
    await tester.pump(const Duration(milliseconds: 110));
    expect(hub.levels.last, 0.3); // 0.5 × 0.6, rounded to 0.05

    playing = false;
    await tester.pump(const Duration(milliseconds: 100));
    expect(hub.levels.last, 0);

    driver.stop();
    expect(driver.running, isFalse);
  });
}
