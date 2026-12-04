#ifndef RUNNER_DROP_BRIDGE_H_
#define RUNNER_DROP_BRIDGE_H_

#include <flutter/flutter_engine.h>
#include <windows.h>

// Bridges file drag-and-drop from Explorer into the elevated app.
//
// UIPI blocks OLE drag-and-drop from a medium-integrity explorer.exe to a
// high-integrity window, which is what desktop_drop's IDropTarget relies on.
// The legacy WM_DROPFILES path can be re-enabled with message filters, so the
// runner accepts dropped files itself and forwards them to Dart through the
// quickefi/drop channel.
void RegisterDropBridge(flutter::FlutterEngine* engine, HWND window,
                        HWND flutter_view);

// Handles WM_DROPFILES delivered to the top-level window.
bool HandleDropMessage(HWND window, UINT message, WPARAM wparam);

#endif  // RUNNER_DROP_BRIDGE_H_
