#!/usr/bin/env bash
# Tests for plugins/cc-handoff/hooks/consume-handoff.sh. Run: bash tests/consume-handoff/test.sh
set -uo pipefail

hook="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/plugins/cc-handoff/hooks/consume-handoff.sh"
fail=0
tmpdirs=()
trap 'rm -rf "${tmpdirs[@]}"' EXIT

assert_eq() {
  if [[ "$2" != "$3" ]]; then echo "FAIL: $1 -- expected '$2', got '$3'"; fail=1; else echo "ok: $1"; fi
}

new_project() {
  tmp="$(mktemp -d)"
  tmpdirs+=("$tmp")
}

run_hook() { # source [cwd]; hooks.json runs the script directly, so do the same here
  jq -n --arg source "$1" --arg cwd "${2:-$tmp}" '{source: $source, cwd: $cwd}' | "$hook" 2>/dev/null
}

context() { jq -r '.hookSpecificOutput.additionalContext' <<<"$1"; }
file_state() { [[ -f "$tmp/HANDOFF.md" ]] && echo kept || echo deleted; }

new_project
assert_eq "without HANDOFF.md the hook is silent" "" "$(run_hook startup)"

new_project
printf '# Handoff\n\nFix "auth" für $USER\n' > "$tmp/HANDOFF.md"
out="$(run_hook startup)"
assert_eq "a normal file is loaded into context" "1" "$(context "$out" | grep -cF 'Fix "auth" für $USER')"
assert_eq "a normal file is kept, as the session may be unrelated" "kept" "$(file_state)"
assert_eq "Claude is told where the file is" "1" "$(context "$out" | grep -cF "$tmp/HANDOFF.md")"
assert_eq "Claude is told to check the file for a newer handoff, then delete it" "1" "$(context "$out" | grep -cF "read the file again. If it changed since you loaded it, another session wrote a newer handoff: keep it and ask which one to continue. Otherwise delete it")"
assert_eq "a second session still finds the file" "$out" "$(run_hook startup)"

new_project
git init -q "$tmp"
mkdir -p "$tmp/sub/dir"
echo "root note" > "$tmp/HANDOFF.md"
assert_eq "a subdirectory start finds the file in the repository root" "1" "$(context "$(run_hook startup "$tmp/sub/dir")" | grep -cxF 'root note')"
echo "sub note" > "$tmp/sub/dir/HANDOFF.md"
assert_eq "a file in the start directory wins over the root" "1" "$(context "$(run_hook startup "$tmp/sub/dir")" | grep -cxF 'sub note')"

new_project
mkdir "$tmp/sub"
echo "note" > "$tmp/HANDOFF.md"
assert_eq "outside a repository parent directories are not searched" "" "$(run_hook startup "$tmp/sub")"

for source in resume clear compact; do
  new_project
  echo "note" > "$tmp/HANDOFF.md"
  assert_eq "$source prints nothing" "" "$(run_hook "$source")"
  assert_eq "$source keeps the file" "kept" "$(file_state)"
done

new_project
head -c 9000 /dev/zero | tr '\0' 'x' > "$tmp/HANDOFF.md"
out="$(run_hook startup)"
assert_eq "a file just under the cap is loaded in full" "1" "$(context "$out" | grep -cE '^x{9000}$')"
assert_eq "a file just under the cap is kept" "kept" "$(file_state)"

# 8,500 characters of text, but 17,000 once JSON escapes the quotes.
new_project
head -c 8500 /dev/zero | tr '\0' '"' > "$tmp/HANDOFF.md"
out="$(run_hook startup)"
assert_eq "Claude is told to read a file that only exceeds the cap as JSON" "1" "$(context "$out" | grep -cF "Read all of $tmp/HANDOFF.md")"
assert_eq "its output stays under the cap" "yes" "$([[ ${#out} -gt 0 && ${#out} -lt 10000 ]] && echo yes || echo no)"

# 10,000 and 12,000 characters are over Claude Code's cap for hook output, 200,000 also over
# the kernel's limit for a single command-line argument.
for size in 10000 12000 200000; do
  new_project
  head -c "$size" /dev/zero | tr '\0' 'x' > "$tmp/HANDOFF.md"
  out="$(run_hook startup)"
  assert_eq "a file of $size characters is kept" "kept" "$(file_state)"
  assert_eq "Claude is told to read the file of $size characters" "1" "$(context "$out" | grep -cF "Read all of $tmp/HANDOFF.md")"
  assert_eq "the output for $size characters stays under the cap" "yes" "$([[ ${#out} -gt 0 && ${#out} -lt 10000 ]] && echo yes || echo no)"
done

# A jq that parses the hook input but fails to build the output.
new_project
echo "note" > "$tmp/HANDOFF.md"
mkdir "$tmp/bin"
printf '#!/usr/bin/env bash\n[[ "$1" == "-r" ]] || exit 1\nexec "%s" "$@"\n' "$(command -v jq)" > "$tmp/bin/jq"
chmod +x "$tmp/bin/jq"
jq -n --arg cwd "$tmp" '{source: "startup", cwd: $cwd}' | PATH="$tmp/bin:$PATH" "$hook" >/dev/null 2>&1
assert_eq "the file survives when the output can't be built" "kept" "$(file_state)"

exit $fail
