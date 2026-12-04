#include "elevation_channel.h"

#include <windows.h>

#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

namespace {

bool IsElevatedProcess() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return false;
  }
  TOKEN_ELEVATION elevation = {};
  DWORD size = sizeof(elevation);
  const BOOL ok = ::GetTokenInformation(token, TokenElevation, &elevation,
                                        sizeof(elevation), &size);
  ::CloseHandle(token);
  return ok != FALSE && elevation.TokenIsElevated != 0;
}

}  // namespace

void RegisterElevationChannel(flutter::FlutterEngine* engine) {
  if (engine == nullptr) {
    return;
  }

  static std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      channel;
  if (channel != nullptr) {
    return;
  }

  channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "quickefi/elevation",
      &flutter::StandardMethodCodec::GetInstance());

  channel->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        if (call.method_name() == "isElevated") {
          result->Success(flutter::EncodableValue(IsElevatedProcess()));
          return;
        }
        result->NotImplemented();
      });
}
