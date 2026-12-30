// Sign-in start, in the same Run key the Sagittarix installers use.
import 'dart:io';

const _runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
const _runValue = 'SagittWidgets';

Future<bool> startsWithWindows() async =>
    (await Process.run('reg', ['query', _runKey, '/v', _runValue])).exitCode == 0;

Future<void> setStartWithWindows(bool on) => Process.run(
  'reg',
  on
      ? ['add', _runKey, '/v', _runValue, '/d', '"${Platform.resolvedExecutable}"', '/f']
      : ['delete', _runKey, '/v', _runValue, '/f'],
);
