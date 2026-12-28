#!/bin/bash
# Compatible with macOS Bash 3.2 and launchd's minimal environment.
set -euo pipefail
umask 077
PATH=/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin
window=600
claude_app=Claude
chat_app=ChatGPT
config="$HOME/.config/ai-badge/.env"
cache="$HOME/Library/Caches/com.example.ai-badge"

die() { printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" >&2; exit 1; }
command -v jq >/dev/null || die "Install jq first."
# Never execute the settings file as shell code.
[[ -f "$config" && ! -L "$config" && -O "$config" ]] || die "Check .env ownership and path."
[[ $(stat -f %Lp "$config") == 600 ]] || die "Set .env permissions to 600."
token=
gist=
while IFS= read -r line || [[ -n $line ]]; do
  case "$line" in
    GITHUB_TOKEN=*) token=${line#*=} ;;
    GIST_ID=*) gist=${line#*=} ;;
    ''|'#'*) ;;
    *) die "Invalid .env line." ;;
  esac
done < "$config"
[[ $gist =~ ^[[:xdigit:]]+$ && $token =~ ^[[:alnum:]_]+$ && $token != YOUR_GITHUB_TOKEN ]] || die "Check GIST_ID and GITHUB_TOKEN."

# Query both processes together. A failed query must never mean Offline.
snapshot=$(osascript - "$claude_app" "$chat_app" <<'APPLESCRIPT'
on run argv
  set resultList to {}
  repeat with appName in argv
    set targetName to contents of appName
    tell application "System Events"
      if exists application process targetName then
        if frontmost of application process targetName then
          set end of resultList to "active"
        else
          set end of resultList to "background"
        end if
      else
        set end of resultList to "closed"
      end if
    end tell
  end repeat
  return (item 1 of resultList) & " " & (item 2 of resultList)
end run
APPLESCRIPT
) || die "System Events failed. Check Automation permissions."
[[ $snapshot =~ ^(active|background|closed)\ (active|background|closed)$ ]] || die "Unexpected process data."
mkdir -p "$cache"
cd "$cache"
now=$(date +%s)
badge() {
  local file=$1 status=$2 label=$3 message=$4 color=$5 last=
  case "$status" in
    closed) rm -f "$file"; message=Offline; color=555555 ;;
    active) printf '%s\n' "$now" > "$file" ;;
    background)
      if [[ -f $file ]]; then last=$(cat "$file"); fi
      if [[ ! $last =~ ^[1-9][0-9]{0,10}$ ]] || (( last > now || now - last >= window )); then
        message=Snoozing
        color=E5A50A
      fi ;;
  esac
  jq -cn --arg l "$label" --arg m "$message" --arg c "$color" \
    '{schemaVersion:1,label:$l,message:$m,color:$c}'
}
coding=$(badge last-claude "${snapshot% *}" "$claude_app" Coding D97757)
codex=$(badge last-chat "${snapshot#* }" "$chat_app" Working 10A37F)
# Gist expects each file's content as a JSON string.
payload=$(jq -cn --arg a "$coding" --arg b "$codex" \
  '{files:{"coding.json":{content:$a},"codex.json":{content:$b}}}')
state="state-$gist"
if [[ -f $state ]] && [[ $(cat "$state") == "$payload" ]]; then exit 0; fi

# Pass the header on stdin so the token stays out of process arguments.
code=$(printf 'Authorization: Bearer %s\n' "$token" | curl -q -sS \
  --connect-timeout 5 --max-time 20 -o /dev/null -w '%{http_code}' \
  -X PATCH -H @- -H 'Accept: application/vnd.github+json' \
  -H 'Content-Type: application/json' --data-binary "$payload" \
  "https://api.github.com/gists/$gist") || die "Network failure. Will retry."
[[ $code == 200 ]] || die "GitHub HTTP $code. State unchanged."
tmp=$(mktemp ./state.XXXXXX)
printf '%s\n' "$payload" > "$tmp"
mv -f "$tmp" "$state"
