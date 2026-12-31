# Matter Desk screenshots

**English** · [日本語](screenshots.ja.md) · [简体中文](screenshots.zh-CN.md)

[Back to the README](../README.md) · [Build on your Mac](../README.md#build) · [Hardware verification in Chinese](hardware-verification.md)

These five views show Matter Desk 1.3.0 in English, the default language. Use **Language** at the bottom of the sidebar to switch languages. All devices, rooms, readings and test results shown here are sample data.

[Overview](#device-overview) · [Lights](#light-controls) · [Replay](#subscription-replay) · [Recording](#multi-device-recording) · [Stability](#stability-tests)

## Device overview

Filter devices by room or MCP permission. Each card shows live readings, the connection type and controller slots in use. Select the subscription count to review recent records.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshots/overview-dark.png">
  <img src="screenshots/overview.png" alt="A nine-device overview with a living room light, a temperature and humidity sensor, a plug, a bridge, switches, a shade, a fan and a contact sensor">
</picture>

[Light appearance](screenshots/overview.png) · [Dark appearance](screenshots/overview-dark.png)

## Light controls

Drag the sliders to preview brightness and color temperature. Select Apply to send those settings. The power button switches the light immediately. You can also [control a light with Codex](../README.md#control-a-light-with-natural-language).

![On/off, brightness and color temperature controls for a Thread light](screenshots/light.png)

## Subscription replay

The counters keep updating while the chart stays at the point you selected. Start a recording to preserve future readings, or [compare a snapshot with Home Assistant History](replay.md#command-line).

![Subscription counts, recording controls and a half-hour temperature chart for a sensor](screenshots/replay.png)

## Multi-device recording

Select devices to preview how many records and files you can save now. Choose a duration and the number of records per file. Stop individual recordings as needed. Open a recording directory to browse its files or export a shared activity timeline. [Recording commands](archives.md#command-line)

![Selected devices, overwritten records, initial archive size, duration and records per file](screenshots/archives.png)

## Stability tests

Choose devices, the number of rounds and the sampling interval. Select a device row to inspect each round and compare median, 95th percentile and maximum read times. [Test and reporting commands](lab.md#examples)

![Read-only checks, device-level summaries and a bar chart of read times by round](screenshots/stability.png)
