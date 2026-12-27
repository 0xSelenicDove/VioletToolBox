#!/bin/sh
# Finds a .NET SDK and runs it. Usage: macos/build.sh build|run|publish [args]
set -eu
for d in "${DOTNET_ROOT:-}" /usr/local/share/dotnet /opt/homebrew/opt/dotnet@8/libexec /opt/homebrew/opt/dotnet/libexec \
         /Applications/Unity/Hub/Editor/*/Unity.app/Contents/Resources/Scripting/DotNetSdk; do
  [ -n "$d" ] && [ -x "$d/dotnet" ] && [ -d "$d/sdk" ] && { export DOTNET_ROOT="$d"; break; }
done
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
[ -x "${DOTNET_ROOT:-}/dotnet" ] || { echo "No .NET SDK found; install one with: brew install dotnet@8" >&2; exit 1; }
exec "$DOTNET_ROOT/dotnet" "$@"
