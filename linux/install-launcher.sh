#!/bin/sh
# Register this bundle in the current user's application menu.
set -eu
bundle=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
data=${XDG_DATA_HOME:-"$HOME/.local/share"}
id=dev.swar.hello_res
icon=icons/hicolor/192x192/apps/$id.png

test -x "$bundle/hello_res" || {
  echo "Run install-launcher.sh from a built Hello Res bundle." >&2
  exit 1
}
# Desktop Exec values have two levels of escaping and expand % field codes.
executable=$(printf '%s' "$bundle/hello_res" | sed 's/\\/\\\\\\\\/g; s/["$`]/\\\\&/g; s/%/%%/g')
desktop-file-install --dir="$data/applications" \
  --set-key=Exec --set-value="\"$executable\" %f" \
  "$bundle/share/applications/$id.desktop"
install -Dm644 "$bundle/share/$icon" "$data/$icon"
