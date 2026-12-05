#!/usr/bin/env bash
set -euo pipefail

output="${1:?Provide an absolute preview output directory}"
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$output"

sdk="$(xcrun --sdk macosx --show-sdk-path)"
src=ios/NinebotDashX
xcrun swiftc -suppress-warnings -target "$(uname -m)-apple-ios17.0-macabi" -sdk "$sdk" \
  -F "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -I "$sdk/System/iOSSupport/usr/include" -L "$sdk/System/iOSSupport/usr/lib" \
  "$src"/{DashCanvas,DashboardRenderer,TelemetryModels,StockVehicleTelemetry,VehicleBLEFrame,Localization,VehicleNavigationPolicy,ThemeResources,RideRoute,NavigationHUD,PhoneMapCapture,DownloadedThemeStore,DownloadedThemeRenderer,DownloadedVectorTheme,DownloadedVectorRenderer,DashboardThemes,NinebotProtocol}.swift \
  "$src"/NinebotThemes/*.swift ios/Tests/ThemeScreenPreviews/main.swift -o "$scratch/render"
"$scratch/render" "$output" "$src/NinebotThemes/store/v3"
