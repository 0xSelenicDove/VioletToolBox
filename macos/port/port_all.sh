#!/bin/sh
# Regenerates the AXAML views from the WPF originals on the `upstream` branch.
# Overwrites the generated .axaml files: put hand fixes in the converter or in patch_xaml.py.
set -eu
cd "$(git rev-parse --show-toplevel)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
for f in MainWindow Window1 HorizontalBattery SuperRepair/RepairSuperWindow SuperRepair/SuperSizeMismatchWindow; do
  git show "upstream:VioletToolBox/$f.xaml" > "$tmp/in.xaml"
  python3 -I macos/port/port_xaml.py "$tmp/in.xaml" "VioletToolBox/$f.axaml"
done
