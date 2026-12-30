// Keeps the single widgets window on the desktop layer: borderless, no
// taskbar button, never activated, owned by the desktop host (Progman) so
// "Show desktop" (Win+D) leaves it visible, and clipped to the widgets so
// clicks elsewhere reach the desktop icons. Plain dart:ffi on purpose: the
// handful of WinAPI calls is smaller than the win32 package's API surface.
//
// The same window leaves that layer for two things: the settings panel (an
// ordinary active window) and a module calling the user (on top, but without
// taking the keyboard).
import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:ui' show Rect, Size;

import 'package:ffi/ffi.dart';

final _user32 = DynamicLibrary.open('user32.dll');
final _gdi32 = DynamicLibrary.open('gdi32.dll');

final _findWindow = _user32.lookupFunction<
    IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
    int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
final _isWindow = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindow');
final _getWindowLongPtr = _user32.lookupFunction<
    IntPtr Function(IntPtr, Int32), int Function(int, int)>('GetWindowLongPtrW');
final _setWindowLongPtr = _user32.lookupFunction<
    IntPtr Function(IntPtr, Int32, IntPtr),
    int Function(int, int, int)>('SetWindowLongPtrW');
final _setWindowPos = _user32.lookupFunction<
    Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
    int Function(int, int, int, int, int, int, int)>('SetWindowPos');
final _showWindow = _user32.lookupFunction<Int32 Function(IntPtr, Int32),
    int Function(int, int)>('ShowWindow');
final _setForegroundWindow = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('SetForegroundWindow');
final _getForegroundWindow = _user32
    .lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');
final _getWindow = _user32.lookupFunction<IntPtr Function(IntPtr, Uint32),
    int Function(int, int)>('GetWindow');
final _isWindowVisible = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindowVisible');
final _isIconic = _user32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsIconic');
final _dwmGetWindowAttribute = DynamicLibrary.open('dwmapi.dll').lookupFunction<
    Int32 Function(IntPtr, Uint32, Pointer<Void>, Uint32),
    int Function(int, int, Pointer<Void>, int)>('DwmGetWindowAttribute');
final _setWindowRgn = _user32.lookupFunction<
    Int32 Function(IntPtr, IntPtr, Int32), int Function(int, int, int)>(
  'SetWindowRgn',
);
final _systemParametersInfo = _user32.lookupFunction<
    Int32 Function(Uint32, Uint32, Pointer<Void>, Uint32),
    int Function(int, int, Pointer<Void>, int)>('SystemParametersInfoW');
final _getDpiForWindow = _user32.lookupFunction<Uint32 Function(IntPtr),
    int Function(int)>('GetDpiForWindow');
final _createRectRgn = _gdi32.lookupFunction<
    IntPtr Function(Int32, Int32, Int32, Int32),
    int Function(int, int, int, int)>('CreateRectRgn');
final _combineRgn = _gdi32.lookupFunction<
    Int32 Function(IntPtr, IntPtr, IntPtr, Int32),
    int Function(int, int, int, int)>('CombineRgn');
final _deleteObject = _gdi32
    .lookupFunction<Int32 Function(IntPtr), int Function(int)>('DeleteObject');

const _gwlExStyle = -20;
const _gwlpHwndParent = -8; // sets the owner of a top-level window
const _wsExToolWindow = 0x00000080;
const _wsExNoActivate = 0x08000000;
const _wsExAppWindow = 0x00040000;
const _hwndTop = 0;
const _hwndBottom = 1;
const _hwndTopmost = -1;
const _hwndNotTopmost = -2;
const _swHide = 0;
const _gwHwndNext = 2;
const _dwmwaCloaked = 14;
const _swpNoActivate = 0x0010;
const _swpFrameChanged = 0x0020;
const _swpShowWindow = 0x0040;
const _rgnOr = 2;
const _spiGetWorkArea = 0x0030;
const _spiIconHorizontalSpacing = 0x000D;
const _spiIconVerticalSpacing = 0x0018;

enum WindowLayer {
  /// Not shown at all.
  hidden,

  /// Under every other window, never active.
  desktop,

  /// Above every other window, still never active.
  call,

  /// An ordinary window in front, with the keyboard.
  panel,
}

int _hwnd = 0;
WindowLayer _layer = WindowLayer.desktop;
int _owner = 0;
Rect _area = Rect.zero;

int _find(String cls, String? title) => using((arena) {
      final c = cls.toNativeUtf16(allocator: arena);
      final t = title == null ? nullptr : title.toNativeUtf16(allocator: arena);
      return _findWindow(c, t.cast());
    });

/// Work area of the primary monitor in physical pixels.
Rect workArea() => using((arena) {
      final rect = arena<Int32>(4);
      _systemParametersInfo(_spiGetWorkArea, 0, rect.cast(), 0);
      return Rect.fromLTRB(
        rect[0].toDouble(),
        rect[1].toDouble(),
        rect[2].toDouble(),
        rect[3].toDouble(),
      );
    });

/// Desktop icon spacing in physical pixels (one grid cell).
Size iconCell() => using((arena) {
      final v = arena<Int32>();
      _systemParametersInfo(_spiIconHorizontalSpacing, 0, v.cast(), 0);
      final w = v.value;
      _systemParametersInfo(_spiIconVerticalSpacing, 0, v.cast(), 0);
      return Size(w.toDouble(), v.value.toDouble());
    });

double dpiScale() => _hwnd == 0 ? 1 : _getDpiForWindow(_hwnd) / 96;

/// Turns the runner window into the widgets window covering the primary work
/// area, on its current layer. Safe to call again (e.g. after Explorer
/// restarts).
Future<void> attachToDesktop() async {
  for (var i = 0; i < 50 && _hwnd == 0; i++) {
    _hwnd = _find('FLUTTER_RUNNER_WIN32_WINDOW', 'SagittWidgets');
    if (_hwnd == 0) await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  if (_hwnd == 0) throw StateError('SagittWidgets window not found');
  _owner = _find('Progman', null);
  if (_owner != 0) _setWindowLongPtr(_hwnd, _gwlpHwndParent, _owner);
  _area = workArea();
  _applyLayer();
}

/// Moves the window to [layer]. Leaving the panel gives the keyboard back to
/// the window the user had before.
void setLayer(WindowLayer layer) {
  if (_hwnd == 0 || layer == _layer) return;
  // Only when the panel still has the keyboard: the user may have clicked
  // another window already.
  final back = _layer == WindowLayer.panel && _getForegroundWindow() == _hwnd
      ? _windowBelow()
      : 0;
  _layer = layer;
  if (back != 0) _setForegroundWindow(back);
  if (layer == WindowLayer.hidden) _showWindow(_hwnd, _swHide);
  _applyLayer();
  if (layer == WindowLayer.panel) _setForegroundWindow(_hwnd);
}

/// Brings an open panel back in front of other windows.
void raisePanel() {
  if (_layer != WindowLayer.panel) return;
  _applyLayer();
  _setForegroundWindow(_hwnd);
}

/// The next window Alt+Tab would offer, or the desktop.
int _windowBelow() => using((arena) {
      final cloaked = arena<Int32>();
      for (var w = _getWindow(_hwnd, _gwHwndNext); w != 0; w = _getWindow(w, _gwHwndNext)) {
        if (_isWindowVisible(w) == 0 || _isIconic(w) != 0) continue;
        final ex = _getWindowLongPtr(w, _gwlExStyle);
        if (ex & (_wsExToolWindow | _wsExNoActivate) != 0) continue;
        cloaked.value = 0; // suspended Store apps and other virtual desktops
        _dwmGetWindowAttribute(w, _dwmwaCloaked, cloaked.cast(), 4);
        if (cloaked.value == 0) return w;
      }
      return _owner;
    });

void _applyLayer() {
  final ex = _getWindowLongPtr(_hwnd, _gwlExStyle) & ~_wsExAppWindow;
  final active = _layer == WindowLayer.panel;
  _setWindowLongPtr(
    _hwnd,
    _gwlExStyle,
    active
        ? (ex | _wsExToolWindow) & ~_wsExNoActivate
        : ex | _wsExToolWindow | _wsExNoActivate,
  );
  void order(int after) => _setWindowPos(
    _hwnd,
    after,
    _area.left.toInt(),
    _area.top.toInt(),
    _area.width.toInt(),
    _area.height.toInt(),
    _swpNoActivate |
        _swpFrameChanged |
        (_layer == WindowLayer.hidden ? 0 : _swpShowWindow),
  );
  switch (_layer) {
    case WindowLayer.hidden || WindowLayer.desktop:
      order(_hwndBottom); // also ends "topmost"
    case WindowLayer.call:
      order(_hwndTopmost);
    case WindowLayer.panel:
      order(_hwndNotTopmost);
      order(_hwndTop);
  }
}

/// Clips the window to [rects] (physical pixels, relative to the window).
/// Null shows the whole window, an empty list nothing of it.
void setRegion(List<Rect>? rects) {
  if (_hwnd == 0) return;
  if (rects == null) {
    _setWindowRgn(_hwnd, 0, 1);
    return;
  }
  final region = _createRectRgn(0, 0, 0, 0);
  for (final r in rects) {
    final part = _createRectRgn(
      r.left.floor(),
      r.top.floor(),
      r.right.ceil(),
      r.bottom.ceil(),
    );
    _combineRgn(region, region, part, _rgnOr);
    _deleteObject(part);
  }
  _setWindowRgn(_hwnd, region, 1); // the system owns the region now
}

/// Fires when Explorer has restarted (its desktop window was replaced), after
/// which [attachToDesktop] must run again.
Stream<void> explorerRestarted() =>
    Stream<void>.periodic(const Duration(seconds: 2)).where((_) {
      if (_owner != 0 && _isWindow(_owner) != 0) return false;
      // Old desktop gone: wait until Explorer has made a new one.
      _owner = 0;
      return _find('Progman', null) != 0;
    });

final _getAsyncKeyState = _user32
    .lookupFunction<Int16 Function(Int32), int Function(int)>('GetAsyncKeyState');

/// Whether Esc is held right now (the window never has keyboard focus).
bool escapeDown() => _getAsyncKeyState(0x1B) & 0x8000 != 0;

final _kernel32 = DynamicLibrary.open('kernel32.dll');
final _openMutex = _kernel32.lookupFunction<
    IntPtr Function(Uint32, Int32, Pointer<Utf16>),
    int Function(int, int, Pointer<Utf16>)>('OpenMutexW');
final _createMutex = _kernel32.lookupFunction<
    IntPtr Function(Pointer<Void>, Int32, Pointer<Utf16>),
    int Function(Pointer<Void>, int, Pointer<Utf16>)>('CreateMutexW');

/// False when another SagittWidgets already runs in this session (two would
/// stack two layers and overwrite each other's requests). The mutex lives
/// until the process ends.
bool claimSingleInstance() => using((arena) {
      final name = r'Local\SagittWidgets'.toNativeUtf16(allocator: arena);
      if (_openMutex(0x00100000, 0, name) != 0) return false; // SYNCHRONIZE
      _createMutex(nullptr, 0, name);
      return true;
    });
