# Network Watch

A lightweight macOS network monitor that tracks:

- live download and upload speed
- optional constant full-speed download load
- optional constant full-speed upload load
- manual 10-second download benchmarks
- manual 10-second upload benchmarks
- live ping/round-trip latency to a configurable host
- short-window latency average, jitter, min/max, and packet loss
- multiple preset or custom ping targets with per-server results
- preset or custom speed-test download URLs
- multi-gigabit download presets and same-server benchmark streams
- internet drops and restore events
- high-ping warnings
- displayed target hostnames, URLs, and resolved IP addresses
- manual traceroute runs with saved output
- separate logs for samples, errors, outages, and app events

## Build

```sh
./Scripts/build_app.sh
```

The app bundle is created at:

```text
build/Network Watch.app
```

## Run During Development

```sh
swift run NetworkWatch
```

## Logs

Network Watch writes logs to:

```text
~/Library/Logs/NetworkWatch/
```

Files:

- `everything.log`
- `network-samples.csv`
- `ping-targets.csv`
- `speedtests.csv`
- `traceroutes.log`
- `errors.log`
- `outages.log`
- `events.log`

The app also has an **Open Logs** button.
