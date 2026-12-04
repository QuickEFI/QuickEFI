#ifndef RUNNER_ELEVATION_CHANNEL_H_
#define RUNNER_ELEVATION_CHANNEL_H_

#include <flutter/flutter_engine.h>

// Registers the quickefi/elevation channel.
//
// The Windows runner is built with a requireAdministrator manifest, so the
// process is already elevated at startup. The channel exposes "isElevated"
// so the Dart side can verify the token without spawning PowerShell.
void RegisterElevationChannel(flutter::FlutterEngine* engine);

#endif  // RUNNER_ELEVATION_CHANNEL_H_
