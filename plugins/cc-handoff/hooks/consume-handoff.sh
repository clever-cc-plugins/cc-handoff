#!/usr/bin/env bash
# SessionStart: if HANDOFF.md exists at the start of a fresh session, read it
# into context and delete it, so it can't be re-consumed on a later start.
# A file too long for hook output stays in place, and Claude reads it instead.
# Only fires on "startup" (not "resume"/"clear"/"compact"), so continuing an
# existing session never deletes a HANDOFF.md written earlier in that same
# session. This only deletes the working-tree copy — if HANDOFF.md was
# already committed and pushed, the deletion still needs to be committed and
# pushed too, or the file will reappear (and be re-consumed) on machines that
# pull the old commit.
input=$(cat)
source=$(echo "$input" | jq -r '.source // ""')
case "$source" in
  startup) ;;
  *) exit 0 ;;
esac

cwd=$(echo "$input" | jq -r '.cwd // "."')
file="$cwd/HANDOFF.md"
[ -f "$file" ] || exit 0

emit() {
  jq -n --arg context "$1" '{"hookSpecificOutput": {"hookEventName": "SessionStart", "additionalContext": $context}}'
}

content=$(cat "$file") || exit 0

# Claude Code cuts hook output over 10,000 characters down to a preview. Leave a
# longer file in place and have Claude read it, so nothing is lost.
if [ "${#content}" -gt 9000 ]; then
  emit "A HANDOFF.md file from the previous session was found, but it is too long to load automatically. Read all of $file, delete it so a later session doesn't pick it up again, continue from where the last session left off, and let the user know context was restored."
  exit 0
fi

preamble="A HANDOFF.md file from the previous session was found and has been consumed (deleted). Read it, continue from where the last session left off, and let the user know context was restored."

# Delete only once the content has been handed over.
emit "$preamble"$'\n\n---\n\n'"$content" && rm -f "$file"
exit 0
