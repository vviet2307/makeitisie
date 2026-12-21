#!/bin/sh
# Switches the app's bundle identifiers and App Group to your own prefix, so
# Xcode can register them on your Apple account.
#
#   ./scripts/set-bundle-prefix.sh com.yourname
#
# gives com.yourname.makeitisie (app), com.yourname.makeitisie.widgets
# (Live Activity), com.yourname.makeitisie.tests and the App Group
# group.com.yourname.makeitisie. Run it again to change the prefix again.
set -eu

cd "$(dirname "$0")/.."

new="${1:-}"
if [ -z "$new" ]; then
    echo "Usage: ./scripts/set-bundle-prefix.sh com.yourname" >&2
    exit 1
fi
if ! printf '%s' "$new" | grep -Eq '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$'; then
    echo "\"$new\" is not a valid prefix: use letters, digits and hyphens, in parts" >&2
    echo "separated by dots, like com.yourname." >&2
    exit 1
fi

old=$(sed -n 's/^  bundleIdPrefix: //p' project.yml)
if [ -z "$old" ]; then
    echo "Couldn't read the current prefix (bundleIdPrefix) from project.yml." >&2
    exit 1
fi
if [ "$old" = "$new" ]; then
    echo "The prefix is already $new."
    exit 0
fi

files="project.yml
Makeitisie.xcodeproj/project.pbxproj
Config/Makeitisie.entitlements
Config/MakeitisieWidgets.entitlements
Shared/AppGroup.swift"

echo "$files" | while IFS= read -r file; do
    OLD="$old" NEW="$new" perl -pi -e 's/\Q$ENV{OLD}\E(?=\.makeitisie)/$ENV{NEW}/g; s/^(  bundleIdPrefix: )\Q$ENV{OLD}\E$/$1$ENV{NEW}/' "$file"
done

echo "Prefix changed from $old to $new:"
echo "  App        $new.makeitisie"
echo "  Widget     $new.makeitisie.widgets"
echo "  Tests      $new.makeitisie.tests"
echo "  App Group  group.$new.makeitisie"
echo "If Xcode has the project open, it reloads it. Then pick your Team and press Run."
