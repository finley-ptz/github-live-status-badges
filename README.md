# GitHub Live Status Badges

Show recent desktop activity and average household power on your GitHub profile. A Mac and Home Assistant update separate files in one Gist. No public webhook, server or Cloudflare Worker required.

![Claude demo](https://img.shields.io/badge/Claude-Coding-D97757?style=for-the-badge&labelColor=0d1117&logo=claude&logoColor=white)
![ChatGPT demo](https://img.shields.io/badge/ChatGPT-Working-10A37F?style=for-the-badge&labelColor=0d1117)
![Power demo](https://img.shields.io/badge/24h%20mean-318%20W-18BCF2?style=for-the-badge&labelColor=0d1117&logo=homeassistant&logoColor=white)

*Static examples. The [live snippet](profile-readme/badges.html) includes the OpenAI mark.*

```text
Mac  / launchd          PATCH on change     +-------------------+
  System Events  -------------------------> | coding.json       |
  every minute                              | codex.json        |
                                            |       GitHub Gist | <-- Shields.io <-- Profile README
Home Assistant          PATCH every 30 min  | home.json         |      raw JSON        SVG request
  statistics     -------------------------> +-------------------+
```

> [!IMPORTANT]
> [Secret Gists are readable by anyone with the URL](https://docs.github.com/en/get-started/writing-on-github/editing-and-sharing-content-with-gists/creating-gists). Your profile exposes that URL. Activity, power readings and revision history can reveal routines. Use a dedicated Gist and publish only data you are comfortable sharing. Either publisher can run alone. Remove unused images from the snippet.

## 1. Create the Gist

At [gist.github.com](https://gist.github.com/), create a secret Gist with these three files. Paste one line per file.

**coding.json**
```json
{"schemaVersion":1,"label":"Claude","message":"Offline","color":"555555"}
```
**codex.json**
```json
{"schemaVersion":1,"label":"ChatGPT","message":"Offline","color":"555555"}
```
**home.json**
```json
{"schemaVersion":1,"label":"24h mean","message":"Waiting","color":"18BCF2"}
```

Copy the last path segment of the Gist page as `YOUR_GIST_ID`. Create an [expiring personal access token](https://github.com/settings/personal-access-tokens/new) with account permission **Gists → Read and write** for each publisher. A classic token with the `gist` scope also works. This access can cover other Gists on the account. Keep tokens out of URLs, logs and commits.

## 2. Run the Mac publisher

Run from the repository root in a logged-in macOS desktop session. Requires Bash, curl, osascript and jq. Install jq with `brew install jq` if missing.

```bash
mkdir -p "$HOME/.local/bin" "$HOME/.config/ai-badge" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
install -m 755 macos/watch-ai-apps.sh "$HOME/.local/bin/watch-ai-apps.sh"
config="$HOME/.config/ai-badge/.env"
test -e "$config" || install -m 600 macos/env.example "$config"
nano "$config"
```

Replace both placeholders. Enter the raw token without a Bearer prefix. Run once and check the two files on GitHub before scheduling.

```bash
"$HOME/.local/bin/watch-ai-apps.sh"
```

| Observed at the minute check | Claude | ChatGPT |
| --- | --- | --- |
| Frontmost now or seen in front less than 10 minutes ago, still running | Coding | Working |
| Running without recent focus | Snoozing | Snoozing |
| Process closed | Offline | Offline |

Closing a window may leave a process running. Quit with Cmd+Q to clear its timer at the next check. Brief focus changes between checks can be missed. The labels describe the desktop apps, including ChatGPT in the historical `codex.json` slot. No terminal sessions or actual coding activity are detected.

Edit `window`, `claude_app` or `chat_app` near the top of the script to tune detection. Use exact System Events process names. Reinstall the script after editing.

### Schedule with launchd

Disable any older publisher targeting these same files first. The commands below install a per-user agent with absolute paths.

```bash
agent="$HOME/Library/LaunchAgents/com.example.ai-badge.plist"
domain="gui/$(id -u)"
launchctl bootout "$domain/com.example.ai-badge" 2>/dev/null || true
cp macos/com.example.ai-badge.plist "$agent"
plutil -replace ProgramArguments.0 -string "$HOME/.local/bin/watch-ai-apps.sh" "$agent"
plutil -replace StandardErrorPath -string "$HOME/Library/Logs/ai-badge.log" "$agent"
plutil -lint "$agent" && launchctl bootstrap "$domain" "$agent"
launchctl print "$domain/com.example.ai-badge"
```

Only changed payloads trigger a [Gist PATCH](https://docs.github.com/en/rest/gists/gists#update-a-gist). The cache advances after HTTP 200. Network failures time out within 20 seconds and pending changes retry on the next run. Sleeping or disconnected Macs leave the last published value visible.

## 3. Connect Home Assistant

1. Merge [configuration.yaml](home-assistant/configuration.yaml) into your existing `sensor:` and `rest_command:` sections. Replace `sensor.your_power_sensor` with a **W** sensor and `YOUR_GIST_ID` with the same Gist ID.
2. Copy the line from [secrets.yaml.example](home-assistant/secrets.yaml.example) into Home Assistant's `secrets.yaml`. Keep **Bearer** and the space before the token.
3. Append [automation.yaml](home-assistant/automation.yaml) to `automations.yaml` if you use `automation: !include automations.yaml`. Check configuration and restart Home Assistant.
4. In Developer Tools → States, confirm `sensor.badge_power_mean_24h`. Adjust the payload if the assigned ID differs. In Developer Tools → Actions, run `rest_command.publish_home_badge` and inspect `home.json`.

The [statistics sensor](https://www.home-assistant.io/integrations/statistics/) takes the arithmetic mean of available samples from the last 24 hours. An uneven reporting interval can bias the mean. Early results may cover less than a day. Watts measure power. Daily energy would require a separate calculation in kWh. Missing numeric results display **Unavailable**.

The [REST command](https://www.home-assistant.io/integrations/rest_command/) sends only the home file at minute 00 and 30. All requests are outbound. Treat traces and response bodies as sensitive because GitHub may return the entire Gist.

## 4. Add the badges to your profile

Open [badges.html](profile-readme/badges.html), replace `YOUR_GITHUB_USERNAME` and `YOUR_GIST_ID` throughout and paste the block into your profile README. On macOS you can copy the finished block directly.

```bash
owner=YOUR_GITHUB_USERNAME
gist=YOUR_GIST_ID
sed -e "s/YOUR_GITHUB_USERNAME/$owner/g" -e "s/YOUR_GIST_ID/$gist/g" profile-readme/badges.html | pbcopy
```

The [Shields endpoint](https://shields.io/badges/endpoint-badge) reads the latest raw file. Keep the path free of revision hashes. Never include a token in the markup.

### Custom OpenAI logo

The ChatGPT badge embeds a white version of the [OpenAI mark from Simple Icons v13](https://cdn.jsdelivr.net/npm/simple-icons@v13/icons/openai.svg). To replace it, start with a trusted, compact SVG in the desired color. Generate the value after `logo=` with this one-liner.

```bash
printf '%s' 'data:image/svg%2Bxml;base64,'; base64 < logo.svg | tr -d '\n' | sed 's/+/%2B/g;s@/@%2F@g;s/=/%3D/g'; echo
```

Encoding the plus sign prevents form decoding from turning it into a space. Keep `&amp;` between HTML query parameters. Brand marks belong to their respective owners and are excluded from the project's MIT license.

## Troubleshooting

| Symptom | Check |
| --- | --- |
| System Events denied or error -1743 | Run manually and allow the requesting app under System Settings → Privacy & Security → Automation → System Events. Check the scheduled run separately. Terminal approval may not cover launchd. |
| Agent appears idle | Inspect `~/Library/Logs/ai-badge.log` and the last exit code in `launchctl print "gui/$(id -u)/com.example.ai-badge"`. Success is silent. |
| GitHub 401, 403 or 404 | Check token expiry, Gist permissions, owner and ID. Check rate limits before retrying. For Home Assistant, inspect the automation trace. |
| Gist manually changed | Remove only the matching `state-<gist-id>` file in `~/Library/Caches/com.example.ai-badge/` to force a fresh upload. |
| Old image on GitHub | Compare the Gist, revision-free raw URL, Shields URL and profile in that order. Raw content, Shields and GitHub's image proxy can cache independently. Wait for refresh. For a one-time test change the image URL by appending `&amp;v=2`. |
| Missing logo | Check the encoded data URI for line breaks. If a proxy rejects long URLs, remove the custom logo parameter. |

## Stop publishing

```bash
launchctl bootout "gui/$(id -u)/com.example.ai-badge"
rm -f "$HOME/Library/LaunchAgents/com.example.ai-badge.plist"
```

Disable the Home Assistant automation, remove the REST command and credentials, revoke dedicated tokens and remove the profile images. Delete the Gist if you want to take its history offline. Cached copies may remain.

## License

[MIT](LICENSE)
