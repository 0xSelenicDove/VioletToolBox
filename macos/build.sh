#!/bin/sh
# Finds a .NET 11 SDK and runs it. Usage: macos/build.sh build|run|publish [args]
set -eu
for d in "${DOTNET_ROOT:-}" /usr/local/share/dotnet /opt/homebrew/opt/dotnet@11/libexec /opt/homebrew/opt/dotnet/libexec \
         /Applications/Unity/Hub/Editor/*/Unity.app/Contents/Resources/Scripting/DotNetSdk; do
  [ -n "$d" ] && [ -x "$d/dotnet" ] && ls -d "$d"/sdk/11.* >/dev/null 2>&1 && { export DOTNET_ROOT="$d"; break; }
done
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
ls -d "${DOTNET_ROOT:-}"/sdk/11.* >/dev/null 2>&1 || { echo "No .NET 11 SDK found; install one with: brew install dotnet@11" >&2; exit 1; }
exec "$DOTNET_ROOT/dotnet" "$@"
