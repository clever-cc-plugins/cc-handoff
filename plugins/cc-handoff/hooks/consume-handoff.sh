#!/usr/bin/env bash
# SessionStart: if HANDOFF.md exists at the start of a fresh session, load it
# into context. The hook never deletes the file: it can't tell whether this
# session is the one meant to continue the work or an unrelated one (a scripted
# `claude -p` run, a parallel session). Claude deletes it on taking up the work.
# A file too long for hook output isn't loaded; Claude reads it instead.
# Only fires on "startup" (not "resume"/"clear"/"compact"), so continuing an
# existing session never picks up a HANDOFF.md written earlier in that same
# session.
input=$(cat)
source=$(echo "$input" | jq -r '.source // ""')
case "$source" in
  startup) ;;
  *) exit 0 ;;
esac

# The start directory wins; otherwise look in the repository root.
cwd=$(echo "$input" | jq -r '.cwd // "."')
file="$cwd/HANDOFF.md"
if [ ! -f "$file" ]; then
  root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
  file="$root/HANDOFF.md"
  [ -f "$file" ] || exit 0
fi

to_json() {
  printf '%s' "$1" | jq -Rs '{"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": .}}'
}

content=$(cat "$file") || exit 0

found="A HANDOFF.md file from a previous session was found at $file. It is still there, because this session may not be the one meant to continue that work."
rules="- If the user wants to continue that work: read the file again. If it changed since you loaded it, another session wrote a newer handoff: keep it and ask which one to continue. Otherwise delete it so no later session picks it up, continue where the last session left off, and tell the user context was restored.
- If the user asks for something unrelated, or this is an automated run with its own task: leave the file and do only what was asked.
- If unclear (for example, the user only says hello): mention the handoff and ask whether to continue it. Keep the file until they say yes."

output=$(to_json "$found"$'\n\n'"$rules"$'\n\n---\n\n'"$content") || exit 0

# Claude Code cuts hook output over 10,000 characters down to a preview. Have
# Claude read a longer file itself.
if [ "${#output}" -ge 10000 ]; then
  output=$(to_json "$found It is too long to load automatically. Read all of $file before you continue that work or delete the file."$'\n\n'"$rules") || exit 0
fi

printf '%s\n' "$output"
exit 0
