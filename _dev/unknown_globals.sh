#!/bin/bash
# Usage: unknown_globals.sh <addon-root> <scratch>
# Lists capitalized global calls that are not defined by the addon (incl. the
# compat layer), not defined/called in 3.3.5 FrameXML and not a C API function
# of the 3.3.5 client (_dev/api335.txt, extracted from the wowdecomp script tables).
# <scratch> must contain iface/ (3.3.5 FrameXML, e.g.
# curl -sL https://codeload.github.com/wowgaming/3.3.5-interface-files/tar.gz/HEAD | tar xz --strip-components=1 -C <scratch>/iface)
R="$1"; S="$2"; D="$(dirname "$0")"
find "$R" -name '*.lua' -not -path '*/Libs/*' -not -path '*/EllesmereUILocales/*' -not -path '*/Compat/*' -print0 | xargs -0 cat | perl -ne 's/--.*$//; while(/(?<![\w.:\x27"])([A-Z][A-Za-z0-9_]+)\s*\(/g){print "$1\n"}' | sort | uniq -c | sort -rn > "$S/called.txt"
find "$R" -name '*.lua' -print0 | xargs -0 cat | perl -ne 'while(/(?:function\s+(?:[\w.]+[.:])?|local\s+)([A-Z][A-Za-z0-9_]+)/g){print "$1\n"} while(/^\s*([A-Z][A-Za-z0-9_]+)\s*=/g){print "$1\n"} while(/local\s+[\w, ]*?\b([A-Z][A-Za-z0-9_]+)\b[\w, ]*=/g){print "$1\n"} while(/\b(?:Def|DefMissing|C\.Def|C\.DefMissing)\(\s*"([A-Z][A-Za-z0-9_]+)"/g){print "$1\n"}' | sort -u > "$S/defined.txt"
cat "$S"/iface/*.lua "$S"/iface/*.xml | perl -ne 'while(/\b([A-Z][A-Za-z0-9_]+)\s*\(/g){print "$1\n"} while(/^\s*([A-Z][A-Za-z0-9_]+)\s*=/g){print "$1\n"}' | sort -u > "$S/fx.txt"
cat "$S/defined.txt" "$S/fx.txt" "$D/api335.txt" "$D/native335.txt" 2>/dev/null | sort -u > "$S/known.txt"
awk 'NR==FNR{d[$1]=1;next} !($2 in d){print}' "$S/known.txt" "$S/called.txt" > "$S/unknown.txt"
wc -l < "$S/unknown.txt"
