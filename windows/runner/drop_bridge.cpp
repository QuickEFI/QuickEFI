#include "drop_bridge.h"

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windows.h>

#include <memory>
#include <string>

#include "utils.h"

namespace {

std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> g_channel;
WNDPROC g_child_wndproc = nullptr;
HWND g_child_window = nullptr;

// WM_COPYGLOBALDATA (undocumented): required to read the HDROP payload that
// explorer.exe puts in shared memory.
constexpr UINT kCopyGlobalData = 0x0049;

using GetDpiForWindowFn = UINT(WINAPI*)(HWND);

UINT WindowDpi(HWND window) {
  static GetDpiForWindowFn get_dpi = nullptr;
  static bool resolved = false;
  if (!resolved) {
    resolved = true;
    const HMODULE user32 = ::GetModuleHandleW(L"user32.dll");
    if (user32 != nullptr) {
      get_dpi = reinterpret_cast<GetDpiForWindowFn>(
          ::GetProcAddress(user32, "GetDpiForWindow"));
    }
  }
  if (get_dpi == nullptr || window == nullptr) {
    return 96;
  }
  return get_dpi(window);
}

void AllowDroppedMessages(HWND window) {
  if (window == nullptr) {
    return;
  }
  ::DragAcceptFiles(window, TRUE);
  const UINT messages[] = {WM_DROPFILES, WM_COPYDATA, kCopyGlobalData};
  for (const UINT message : messages) {
    ::ChangeWindowMessageFilterEx(window, message, MSGFLT_ALLOW, nullptr);
    // The process-wide variant is required for WM_COPYGLOBALDATA, which the
    // shell uses to marshal the HDROP payload into this process.
    ::ChangeWindowMessageFilter(message, MSGFLT_ADD);
  }
}

void ForwardDrop(HWND window, HDROP drop) {
  if (g_channel == nullptr || drop == nullptr) {
    return;
  }

  const UINT count = ::DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
  flutter::EncodableList files;
  for (UINT index = 0; index < count; ++index) {
    const UINT length = ::DragQueryFileW(drop, index, nullptr, 0);
    if (length == 0) {
      continue;
    }
    std::wstring buffer(static_cast<size_t>(length) + 1, L'\0');
    const UINT copied =
        ::DragQueryFileW(drop, index, buffer.data(), length + 1);
    if (copied == 0) {
      continue;
    }
    buffer.resize(copied);
    files.push_back(flutter::EncodableValue(Utf8FromUtf16(buffer.c_str())));
  }

  POINT point = {0, 0};
  ::DragQueryPoint(drop, &point);
  ::DragFinish(drop);

  if (files.empty()) {
    flutter::EncodableMap arguments;
    arguments[flutter::EncodableValue("files")] =
        flutter::EncodableValue(flutter::EncodableList());
    arguments[flutter::EncodableValue("error")] =
        flutter::EncodableValue("DragQueryFile returned no files");
    g_channel->InvokeMethod(
        "drop", std::make_unique<flutter::EncodableValue>(arguments));
    return;
  }

  if (window != nullptr) {
    ::ClientToScreen(window, &point);
  }
  if (g_child_window != nullptr) {
    ::ScreenToClient(g_child_window, &point);
  }

  const UINT dpi = WindowDpi(g_child_window != nullptr ? g_child_window : window);
  const double scale = dpi > 0 ? dpi / 96.0 : 1.0;

  flutter::EncodableMap arguments;
  arguments[flutter::EncodableValue("files")] = flutter::EncodableValue(files);
  arguments[flutter::EncodableValue("x")] =
      flutter::EncodableValue(point.x / scale);
  arguments[flutter::EncodableValue("y")] =
      flutter::EncodableValue(point.y / scale);
  g_channel->InvokeMethod("drop",
                          std::make_unique<flutter::EncodableValue>(arguments));
}

LRESULT CALLBACK ChildDropWndProc(HWND window, UINT message, WPARAM wparam,
                                  LPARAM lparam) {
  if (message == WM_DROPFILES) {
    ForwardDrop(window, reinterpret_cast<HDROP>(wparam));
    return 0;
  }
  if (g_child_wndproc != nullptr) {
    return ::CallWindowProc(g_child_wndproc, window, message, wparam, lparam);
  }
  return ::DefWindowProc(window, message, wparam, lparam);
}

}  // namespace

void RegisterDropBridge(flutter::FlutterEngine* engine, HWND window,
                        HWND flutter_view) {
  if (engine == nullptr) {
    return;
  }
  if (g_channel == nullptr) {
    g_channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        engine->messenger(), "quickefi/drop",
        &flutter::StandardMethodCodec::GetInstance());
  }

  AllowDroppedMessages(window);
  if (flutter_view != nullptr && flutter_view != window) {
    g_child_window = flutter_view;
    g_child_wndproc = reinterpret_cast<WNDPROC>(::SetWindowLongPtrW(
        flutter_view, GWLP_WNDPROC,
        reinterpret_cast<LONG_PTR>(ChildDropWndProc)));
    AllowDroppedMessages(flutter_view);
  }
}

bool HandleDropMessage(HWND window, UINT message, WPARAM wparam) {
  if (message != WM_DROPFILES) {
    return false;
  }
  ForwardDrop(window, reinterpret_cast<HDROP>(wparam));
  return true;
}
