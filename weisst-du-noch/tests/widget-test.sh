#!/bin/sh
# Prüft seite/widget.js mit nachgebauten Scriptable-Klassen (nur auf dem Mac).
cd "$(dirname "$0")/.."
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
T=$(mktemp -d)
{ cat tests/widget-attrappe.js; echo 'const BASIS = "http://test/x/";'; cat seite/tage.js
  sed '$d' seite/widget.js; echo 'await pruefe();'; } > "$T/t.mjs"
"$JSC" -m "$T/t.mjs"
