#!/usr/bin/env bash
# Compiles the Gallop library (src/) with a database connected whose fields are named after every Gallop class and
# member. A bare class name used as an expression (e.g. Url:Parse) is read as a database field when the schema has one,
# so every static call must be fully qualified. Windows (Git Bash) and Linux. Creates a scratch db under ablunit/.
set -eu
cd "$(dirname "$0")/.."
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) DLC="${DLC:-C:/Progress/OpenEdge}"; PY=python; W="pwd -W";; *) DLC="${DLC:-/usr/dlc}"; PY=python3; W="pwd";; esac
DB="ablunit/schema-clash-$$"
mkdir -p "$DB"
ABS="$(cd "$DB" && eval "$W")"
if [ "$(uname -s | cut -c1-5)" = "MINGW" ] || [ "$(uname -s | cut -c1-4)" = "MSYS" ]; then
  cmd //c "$(cygpath -w "$DLC/bin/procopy.bat") $(cygpath -w "$DLC/empty") $(cygpath -w "$ABS/clash")" >/dev/null
else
  "$DLC/bin/procopy" "$DLC/empty" "$ABS/clash" >/dev/null
fi
export MSYS_NO_PATHCONV=1
$PY tests/schemaclash/make_df.py names "$DB/names.txt"
"$DLC/bin/_progres" -b -q -T "$(eval "$W")/ablunit" -p tests/schemaclash/FilterNames.p -param "$ABS/names.txt;$ABS/ok.txt" -cpinternal utf-8 -cpstream utf-8
$PY tests/schemaclash/make_df.py df "$DB/clash.df" "$DB/ok.txt"
"$DLC/bin/_progres" -b -q -db "$ABS/clash" -1 -T "$(eval "$W")/ablunit" -p tests/schemaclash/LoadDf.p -param "$ABS/clash.df" -cpinternal utf-8 -cpstream utf-8
[ -f clash.e ] && { echo "schema load reported errors:"; head -20 clash.e; rm -f clash.e; exit 1; }
"$DLC/bin/_progres" -b -q -db "$ABS/clash" -1 -T "$(eval "$W")/ablunit" -p tests/schemaclash/CompileAll.p -cpinternal utf-8 -cpstream utf-8
