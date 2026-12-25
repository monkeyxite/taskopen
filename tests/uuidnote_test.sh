#!/bin/bash
# Tests for scripts/uuidnote. Uses temporary directories only.
here=$(cd "$(dirname "$0")/.." && pwd); S=$here/scripts/uuidnote
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0; fail=0
ok() { if [ "$2" = 1 ]; then pass=$((pass+1)); echo "  ✓ $1"; else fail=$((fail+1)); echo "  ✗ $1  [$3]"; fi; }
U=7c1f2a40-aaaa-bbbb-cccc-000000000001; V=7c1f2a40-aaaa-bbbb-cccc-000000000002
new() { rm -rf "$T/v"; mkdir -p "$T/v"; export TASKNOTE_ROOT=$T/v; unset TASKNOTE_DIR; }
note() { mkdir -p "$(dirname "$1")"; printf '%s' "$2" > "$1"; }
fm() { printf -- '---\ntask_uuid: %s\n---\nbody\n' "$1"; }

echo; echo "=== uuidnote ==="
new; note "$T/v/Projects/a/review.md" "$(fm $U)"
out=$("$S" --print $U); ok "finds a note in a project folder, any file name" $([ "$out" = "$T/v/Projects/a/review.md" ] && echo 1) "$out"

new; note "$T/v/tasknotes/$U.md" "$(fm $U)"; mkdir -p "$T/v/Archive"; mv "$T/v/tasknotes/$U.md" "$T/v/Archive/renamed.md"
out=$("$S" --print $U); ok "a moved and renamed note is still found" $([ "$out" = "$T/v/Archive/renamed.md" ] && echo 1) "$out"

new; note "$T/v/a.md" "$(fm $V)"
"$S" --print $U >/dev/null 2>&1; ok "another task's note is not matched (exit 1, nothing created)" $([ $? = 1 ] && [ ! -e "$T/v/tasknotes" ] && echo 1)

new; note "$T/v/body.md" "# title
the uuid $U appears only in the body
"
"$S" --print $U >/dev/null 2>&1; ok "uuid only in the body is not matched" $([ $? = 1 ] && echo 1)

new; note "$T/v/late.md" "# no frontmatter first
---
task_uuid: $U
---
"
"$S" --print $U >/dev/null 2>&1; ok "a frontmatter-looking block that is not at the top is not matched" $([ $? = 1 ] && echo 1)

new; note "$T/v/two.md" "---
title: x
---
task_uuid: $U
"
"$S" --print $U >/dev/null 2>&1; ok "key after the frontmatter has closed is not matched" $([ $? = 1 ] && echo 1)

new; note "$T/v/q.md" "---
tags: [a]
task_uuid: \"$(echo $U | tr a-f A-F)\"
---
"
out=$("$S" --print $U); ok "other keys first, quotes and upper case are accepted" $([ "$out" = "$T/v/q.md" ] && echo 1) "$out"

new; note "$T/v/old.md" "$(fm $U)"; sleep 1; note "$T/v/new.md" "$(fm $U)"
out=$("$S" --print $U 2>"$T/err"); ok "duplicates: the newest wins" $([ "$out" = "$T/v/new.md" ] && echo 1) "$out"
ok "duplicates: the other is reported on stderr" $(grep -q old.md "$T/err" && echo 1) "$(cat "$T/err")"

new; mkdir -p "$T/v/x"; note "$T/v/x/n.txt" "$(fm $U)"
"$S" --print $U >/dev/null 2>&1; ok "only .md files are searched" $([ $? = 1 ] && echo 1)

echo; echo "=== creating ==="
new; export EDITOR=true
rm -f "$T/marker"; "$S" $U 'Review $(touch '"$T"'/marker) `touch '"$T"'/marker` ; touch '"$T"'/marker'
f=$T/v/tasknotes/$U.md
ok "a missing note is created in TASKNOTE_DIR" $([ -f "$f" ] && echo 1)
ok "task_uuid is the first frontmatter key" $([ "$(sed -n 1,3p "$f" | tr '\n' '|')" = "---|task_uuid: $U|---|" ] && echo 1) "$(head -3 "$f")"
ok "a hostile description is written as text and never executed" $([ ! -e "$T/marker" ] && grep -qF '$(touch' "$f" && echo 1)
out=$("$S" --print $U); ok "the created note is then found again" $([ "$out" = "$f" ] && echo 1) "$out"

new; export UUID=$U TASK_DESCRIPTION='from env $(touch '"$T"'/marker2)'
"$S" >/dev/null 2>&1; ok "reads UUID and TASK_DESCRIPTION from the environment" $(grep -qF 'from env $(touch' "$T/v/tasknotes/$U.md" && [ ! -e "$T/marker2" ] && echo 1)
unset UUID TASK_DESCRIPTION

new; export TASKNOTE_DIR=$T/v/custom
"$S" $U 'x' >/dev/null 2>&1; ok "TASKNOTE_DIR sets where new notes go" $([ -f "$T/v/custom/$U.md" ] && echo 1); unset TASKNOTE_DIR

echo; echo "=== bad input ==="
new
for bad in '' 'abc;touch x' '../../etc/passwd' '$(id)' 'a b'; do
    "$S" --print "$bad" >/dev/null 2>&1; rc=$?
    ok "invalid uuid '$bad' is refused (exit 2)" $([ $rc = 2 ] && echo 1) "rc=$rc"
done
ok "--print never creates anything" $([ ! -e "$T/v/tasknotes" ] && echo 1)

echo; echo "$pass passed, $fail failed"; [ $fail = 0 ]
