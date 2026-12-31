# swift-mcp-matter

**English** · [日本語](README.ja.md) · [简体中文](README.zh-CN.md)

**Matter Desk 1.3.0** is a native macOS app and a local Model Context Protocol (MCP) server. Inspect Matter devices, replay sensor readings and control a light from Codex or Cursor. The app and all 36 MCP tools share one local controller built on Apple’s `Matter.framework`.

[40-second demo](#video-demo) · [Download Prebuilt](#download-prebuilt) · [Build from source](#build) · [Pair a device](#commission-lan-devices) · [Codex](#connect-codex) · [Cursor](#use-with-cursor) · [MCP tools](#mcp-tools)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/overview-dark.png">
  <img src="docs/screenshots/overview.png" alt="Matter Desk in English with nine devices, room and MCP filters, live readings and the Language selector at the bottom left">
</picture>

*Device Overview in English with sample data.* [Light mode](docs/screenshots/overview.png) · [Dark mode](docs/screenshots/overview-dark.png) · [All five views →](docs/screenshots.md)

Matter Desk is an independent testing tool. New controllers use test vendor ID `0xFFF1`. The project claims no certification or endorsement by the Connectivity Standards Alliance.

## Download Prebuilt

**Apple silicon (arm64) · macOS 15.4+ · Ad-hoc signed and unnotarized** · [简体中文](README.zh-CN.md#直接下载) · [日本語](README.ja.md#ビルド済みアプリのダウンロード)

1. Download `Matter-Desk-v1.3.0-macos-arm64.zip` and its `.sha256` file from [GitHub Releases](https://github.com/wangwayhome/swift-mcp-matter/releases). If the ZIP is unavailable, [build from source](#build).
2. In the download folder, run `shasum -a 256 -c Matter-Desk-v1.3.0-macos-arm64.zip.sha256`. Only proceed if you trust the source and see `OK`.
3. Unzip and drag `Matter Desk.app` to Applications. If macOS blocks the first launch, choose [System Settings → Privacy & Security → Open Anyway](https://support.apple.com/en-us/102445). Alternatively, run `xattr -cr "/Applications/Matter Desk.app"` in Terminal to clear the app’s extended attributes, then reopen it.

For MCP, keep the separate `swift-mcp-matter` CLI in a stable location. Run `./swift-mcp-matter --version` from that folder. If macOS blocks the CLI, approve it separately in Privacy & Security. Use its absolute path in place of `.build/release/swift-mcp-matter` in the examples below.

## Build

You need macOS 15.4 or later, Swift 6.2+ and a macOS SDK with `Matter.framework`. Use Apple Command Line Tools or Xcode 26.2+. If the developer tools are missing, run `xcode-select --install` and check `swift --version` after installation.

From the repository root, build both the app and the CLI. The last line prints the absolute path for your MCP client.

~~~bash
Scripts/build-app.sh release
open ".build/release/Matter Desk.app"
printf '%s\n' "$PWD/.build/release/swift-mcp-matter"
~~~

Matter Desk starts in English. Choose **English**, **简体中文** or **日本語** from **Language** at the bottom of the sidebar or from **Matter Desk → Language** in the menu bar. Changes take effect immediately and persist across launches. Device and room names stay as entered.

For the CLI alone, run `swift build -c release`. Rebuild and restart your client after updating the source.

**Packaging.** Run `Scripts/package-release.sh` to build and verify the ZIP and generate its SHA-256 file and trilingual release notes in `.build/release-dist/`. The default is ad-hoc signing. Set `SIGN_IDENTITY` for Developer ID signing. Also setting `NOTARY_PROFILE` submits the ZIP to Apple using that keychain profile. Publish manually. Keep the `Scripts/package.sh` verification kit in `dist/` private.

Grant local network access when prompted. Your Mac must be on the same LAN as the devices. Matter over Thread also requires a reachable Thread Border Router.

Let your MCP client launch the CLI. It waits for requests on standard input. Only one standalone process can own the controller. For concurrent clients, start Matter Desk first. Each client then opens its own session over a Unix socket restricted to the current user. Check `matter_status.desktop` to see whether the app owns the controller.

## Features

| Task | What you can do |
| --- | --- |
| Find devices | Find devices already on the network and those ready to pair. Use a QR payload or manual code, including for Multi-Admin sharing. |
| Inspect a device | Check endpoints, clusters, attributes, commands, firmware, network diagnostics and fabric capacity. Read individual attributes or invoke cluster commands. |
| Control devices | [Switch a light from Codex](#control-a-light-with-natural-language) and verify its state. Set separate desktop and MCP permissions for lights, outlets, window coverings, fans and thermostats. |
| Follow changes | Subscribe to temperature, humidity, occupancy, contact, battery, power and energy readings. Review switch changes, reboot counts and drops in uptime. |
| Record and replay | Replay the last 16,384 entries per device. [Record up to 16 devices](docs/archives.md#command-line), rotate files automatically and view a shared timeline. Each device can store up to 262,144 records or 64 MiB per run. |
| Compare results | Check overlapping recordings of the same subscription before joining them. Compare a recording or snapshot with Home Assistant (HA) History CSV exports in an [offline interactive report](docs/replay.md#command-line). |
| Test hardware | Run read-only checks, compare capability profiles and measure response times. Opt in to light tests that attempt to restore the original state. Export results as JSON or Markdown. |

## Video demo

**English** · [日本語](README.ja.md#デモ動画) · [English + 日本語](README.zh-CN.md#演示视频)

See how to adjust a light, replay temperature readings, record multiple devices and check response times using sample data.

https://github.com/user-attachments/assets/66f9fca5-43a0-4fff-b2dc-dfe2efe7fa87

## Desktop app and verification

[Light controls](docs/screenshots.md#light-controls) · [Subscription replay](docs/screenshots.md#subscription-replay) · [Multi-device recording](docs/screenshots.md#multi-device-recording) · [Stability tests](docs/screenshots.md#stability-tests) · [Hardware test results in Chinese](docs/hardware-verification.md)

- **Recording.** Select devices, a duration and the number of records per file. Choose the snapshot option to save only what is currently in memory. Open the directory to replay across files or export an HTML timeline. For live counts, run `.build/release/swift-mcp-matter --watch-summary` while the app is open. Keep recordings private because they contain timestamps and readings.
- **Controller slots.** Open the controller overview from the device list. Check vendors, free slots and the local controller across devices. Filter for full devices or export a numbered Markdown table without device names or identifiers. Inconsistent counts remain unverified.
- **Home Assistant.** Press ⌘O or run `.build/release/swift-mcp-matter --inspect-ha diagnostic.json` to inspect a single-device diagnostic export offline. In the app, select a local device before requesting fresh readings. A difference from cached values alone does not establish a synchronization problem.
- **Stability and profiles.** Review read times and saved results. Convert exported rounds with `python3 Scripts/stability_report.py run.json report.html`. Save a baseline before an update, then compare profiles in the app or offline with `--compare-profiles before.json after.json`. See the [lab examples](docs/lab.md#examples).
- **Permissions.** A device’s `read_only` flag blocks writes from both the app and MCP. When you allow desktop control, you can still restrict MCP to `read_only`. The `control` level permits the six `set_*` tools. The `full` level adds raw commands, physical tests, sharing and local removal. New writable pairings use `control`. Existing writable records retain `full`. Change access in the app. Client tool allowlists also apply.

Run the Swift and Python 3 tests and check the MCP tool definitions without contacting devices.

~~~bash
swift test --disable-automatic-resolution
python3 -m unittest discover -s Tests/Scripts
python3 Scripts/verify.py
~~~

With paired devices and the same version of the app running, use a new report path for each read-only hardware check.

~~~bash
python3 Scripts/verify.py --multi --controllers --profiles --report .build/check.json
~~~

The default protocol check uses `--schema-only`. Use `--live` to read paired devices. `--multi` also checks isolation between concurrent sessions and subscriptions. `--controllers` includes fabric counts by vendor. `--profiles` compares capabilities against fresh Inspector queries. Add `--stability-rounds 3 --interval-seconds 5` for three more rounds and a local history entry. These checks never send control commands.

## Connect Codex

**Hardware test.** Codex used the local MCP server to turn a Matter over Thread light on and off and read back its state after each command. Home Assistant, paired with the same bulb via Multi-Admin, recorded both changes.

[Codex CLI](https://developers.openai.com/codex/mcp) can start the server directly on your Mac. Add the following section to `~/.codex/config.toml`, replacing `command` with the absolute path to your `swift-mcp-matter` executable. Edit the existing section if present.

```toml
[mcp_servers.matter]
command = "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
enabled_tools = ["matter_status", "list_devices", "get_device"]
default_tools_approval_mode = "prompt"
```

Run `codex mcp get matter` to check the configuration. Start a new Codex session, check `/mcp`, and try this prompt.

> Call only matter_status and list_devices. Report whether the controller is running, how many devices are paired and how many are reachable. Omit identifiers, names and paths. Do not change any device state.

If `running` is true and the list is empty, the controller has no paired nodes on its own fabric. [Commission a device locally](#commission-lan-devices) first. If you see an Application Support error, check that the client process can write to the controller directory. Even a status query can require writes during initialization.

### Control a light with natural language

The configuration above is read-only. To control a light, **replace** the `enabled_tools` line in `[mcp_servers.matter]` with the line below. Keep `default_tools_approval_mode = "prompt"` and restart Codex.

```toml
enabled_tools = ["matter_status", "list_devices", "get_device", "set_on_off"]
```

`set_on_off` can also control outlets and other devices. In Matter Desk, enable control only for the target light and set its MCP permission to Daily control (`control`). Choose a light that is off. Replace “Test light” with its local name from `list_devices` and send these prompts one at a time.

> Find “Test light” and check that it is a light with exactly one matching on/off endpoint. Ask me first if the target is ambiguous. If the light is off, turn it on and read back its state.

> Turn off that same light and read back its state. Leave brightness and color temperature unchanged.

Check that Codex called `set_on_off` on the same device and endpoint both times and used `get_device` after each command. The endpoint’s `on` value should be `true` after `action = "on"` and `false` after `action = "off"`. A missing `on` value means the state is unconfirmed.

Remove `set_on_off` and restart Codex to return to read-only access. To test dimming separately, add `set_level` and restart. Confirm the light and endpoint, request level 127 (about 50%), then verify with `get_device`.

## Use with Cursor

Add the following to your Cursor MCP configuration and replace the absolute path. This example exposes the full tool list.

```json
{
  "mcpServers": {
    "matter": {
      "command": "/absolute/path/to/swift-mcp-matter/.build/release/swift-mcp-matter"
    }
  }
}
```

Logs go to stderr. stdout is reserved for the MCP protocol.

## Commission LAN devices

Devices already in Home Assistant or Apple Home do not automatically appear in `list_devices`. The server talks directly to Matter devices without a Home Assistant API token. Multi-Admin keeps the original pairing intact.

1. Open a commissioning window in the existing platform to get a temporary pairing code. In Home Assistant, open the Matter device page, select [Share device](https://www.home-assistant.io/integrations/matter/#sharing-a-device-across-platforms) and confirm sharing in the dialog.
2. In Matter Desk, click + to enter the temporary code or open a QR image. You can also call `commission_device` in a trusted local MCP client with the code as the `payload` string. New pairings default to `read_only=true`. Set it to `false` explicitly only for devices you intend to control.
3. Call `list_devices`, then pass the returned integer `node_id` to `get_device` to verify endpoints and state. If the device is full, check the live list of connected fabrics on the original platform. Multiple controllers can share a Test label. Do not remove an entry based on its name or order alone.

For first-time commissioning, use the QR payload or manual code for devices already advertising on the LAN. Supply `wifi_ssid` and `wifi_password` if Wi-Fi setup is required, or `thread_dataset_hex` for initial Thread provisioning. Keep credentials, pairing codes and raw tool results out of chats and public repositories.

**Check the state in Home Assistant**

Each controller manages its own fabric, so the same device can have different node IDs. Use the `node_id` from the local `list_devices` result for MCP calls. After trying the [light control example](#control-a-light-with-natural-language), check the switch and activity history on the Home Assistant device page. The local controller sends commands directly to the device, independently of Home Assistant.

## MCP tools

| Tool | Purpose |
|---|---|
| `matter_status` | Controller, trust snapshot and local nodes |
| `list_operational_devices` | Browse operational service instances, including per-fabric advertisements |
| `list_commissionable_devices` | Browse commissionable devices |
| `commission_device` | Commission with a manual or QR payload, read-only by default |
| `list_devices` | List paired devices with current readings |
| `get_device` | Read one device, its endpoints, readings and permissions |
| `inspect_capabilities` | Get attributes and accepted commands by endpoint or cluster |
| `network_diagnostics` | Read network metrics and capacity. Opt in to per-vendor counts with `include_controllers=true` |
| `preview_target` | Preview target selection and restrictions without a write |
| `watch_device` | Subscribe within this session |
| `get_events` | Page the latest 256 events with `after` and optional `watch_id` |
| `get_watch_overview` | Summarize watches already joined by this session, including counts, capacity and time estimates |
| `get_watch_health` | Check report counts, changes, reachability transitions, activity and retention |
| `get_watch_timeline` | Use `watch_id` and `through` to read up to 512 retained events per page |
| `compare_ha_history` | Compare a selected channel against `--ha-history-reference` data |
| `stop_watch` | Stop only this session’s subscription |
| `start_stability_test` | Start a finite read-only run for one node or `all_devices=true` |
| `get_stability_report` | Read a recent run by ID or the latest run. Use `details=true` for samples |
| `stop_stability_test` | Stop a run owned by this session and retain partial results |
| `capture_device_profile` | Read a portable capability profile |
| `save_device_baseline` | Save one local baseline, up to six per device |
| `list_device_baselines` | List the local baseline summaries for a node |
| `compare_device_baseline` | Compare a fresh read with a specific or the latest baseline |
| `compare_ha_snapshot` | Compare `--ha-reference` output to a fresh Matter read |
| `audit_device` | Run 1–10 read-only checks |
| `run_light_test` | Exercise a light, attempt restoration and verify the result. Requires `confirm=true` |
| `set_on_off` | Turn on, turn off or toggle |
| `set_level` | Level 0–254 with transition time in tenths of a second |
| `set_color` | Hue and saturation or color temperature in mireds |
| `set_cover` | Open, close, stop or set the percent open |
| `set_fan` | Set the fan percentage and read it back |
| `set_thermostat` | Set occupied heating or cooling targets in °C within reported limits |
| `read_attribute` | Read an attribute by path |
| `invoke_command` | Invoke a cluster command with extra confirmation for administrative operations |
| `open_commissioning_window` | Open a 180–900 second window. Requires `confirm=true` since 1.0. The response contains sensitive setup codes |
| `forget_device` | Forget local records with `confirm=true`. The device may retain the fabric |

## Development and security notes

- The controller stores fabric keys and node data in `~/Library/Application Support/SwiftMCPMatter`. Keep this directory private, out of version control and intact.
- The controller uses a test vendor ID. Attestation is strict by default. Run `python3 Scripts/refresh-trust.py` to fetch production PAA and CD signing certificates from the [CSA DCL](https://on.dcl.csa-iot.org/dcl/pki/root-certificates), then restart. Only the desktop app offers a one-time exception for a trusted lab device, marked `unverified_test_device`.
- Existing records keep their prior permissions. New devices default to read-only. Change local permissions in the app. Specify `endpoint` for ambiguous targets. Pass `command_fields` as a JSON object string with decimal field tags and prefix byte strings with `base64:`.
- `acknowledged` records a response. `verified` indicates matching read-back. Covers may still be moving. For light tests, check `restored` before `passed`. The test stops writing if it observes a conflicting change between steps or during command read-back. Disconnection, power loss or force-quit can still prevent restoration.
- Generic commands for door locks, networking, access and credential management require `confirm=true`. Clients can supply this flag automatically. Use independent human confirmation for sensitive operations.
- Subscriptions keep up to 16,384 entries per device in memory. If `get_events` reports a gap, try `get_watch_timeline` with the same watch ID and cursor. Mark any remaining gap and refresh the baseline. Rejoin after reconnecting. Start a new cursor if the watch ID changes.

## License

[MIT](LICENSE)
