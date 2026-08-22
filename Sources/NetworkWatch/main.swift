import AppKit
import Darwin
import Foundation
import Network
import Security
import SwiftUI
import UserNotifications

private let defaultPingHost = "1.1.1.1"
private let fallbackAppVersion = "1.1.0"
private let sampleInterval: TimeInterval = 1
private let defaultInternetOutageVerificationSeconds: TimeInterval = 5
private let fullSpeedTestDuration: TimeInterval = 10
private let defaultBenchmarkStreams = 24
private let maximumBenchmarkStreams = 64
private let continuousDownloadConnections = 24
private let continuousUploadConnections = 8
private let lowMonitorDownloadConnections = 1
private let lowMonitorUploadConnections = 1
private let lowMonitorBytesPerSecond = 300_000
private let continuousDownloadSegmentDuration: TimeInterval = 30
private let continuousUploadSegmentDuration: TimeInterval = 30
private let unifiAutoRefreshInterval: TimeInterval = 5
private let unifiFastRefreshInterval: TimeInterval = 0.5
private let macInterfaceRefreshInterval: TimeInterval = 15
private let unifiReconnectBaseDelay: TimeInterval = 5
private let unifiReconnectMaxDelay: TimeInterval = 60
private let networkWatchBonjourType = "_networkwatch._tcp"
private let minimumUsefulDownloadBytes: UInt64 = 64 * 1024
private let downloadTestURLs = [
    URL(string: "https://ash-speed.hetzner.com/10GB.bin")!,
    URL(string: "https://fsn1-speed.hetzner.com/10GB.bin")!,
    URL(string: "https://nbg1-speed.hetzner.com/10GB.bin")!,
    URL(string: "https://hel1-speed.hetzner.com/10GB.bin")!,
    URL(string: "https://proof.ovh.net/files/10Gb.dat")!,
    URL(string: "http://speedtest.serverius.net/files/10000mb.bin")!,
    URL(string: "https://cachefly.cachefly.net/100mb.test")!,
    URL(string: "https://speedtest.newark.linode.com/100MB-newark.bin")!
]
private let uploadTestURLs = [
    URL(string: "https://speed.cloudflare.com/__up")!,
    URL(string: "https://postman-echo.com/put")!
]
private let fullSpeedTestURL = downloadTestURLs[0]
private let defaultUploadTestURL = uploadTestURLs[0]
private let pingServerPresets = [
    ServerPreset(name: "Cloudflare DNS", value: "1.1.1.1"),
    ServerPreset(name: "Google DNS", value: "8.8.8.8"),
    ServerPreset(name: "Quad9 DNS", value: "9.9.9.9"),
    ServerPreset(name: "OpenDNS", value: "208.67.222.222"),
    ServerPreset(name: "Cloudflare Host", value: "cloudflare.com"),
    ServerPreset(name: "Apple", value: "apple.com")
]
private let speedServerPresets = [
    ServerPreset(name: "Hetzner Ashburn 10 GB", value: "https://ash-speed.hetzner.com/10GB.bin"),
    ServerPreset(name: "Hetzner Falkenstein 10 GB", value: "https://fsn1-speed.hetzner.com/10GB.bin"),
    ServerPreset(name: "Hetzner Nuremberg 10 GB", value: "https://nbg1-speed.hetzner.com/10GB.bin"),
    ServerPreset(name: "Hetzner Helsinki 10 GB", value: "https://hel1-speed.hetzner.com/10GB.bin"),
    ServerPreset(name: "OVH 10 GB", value: "https://proof.ovh.net/files/10Gb.dat"),
    ServerPreset(name: "Serverius 10 GB", value: "http://speedtest.serverius.net/files/10000mb.bin"),
    ServerPreset(name: "Cachefly 100 MB", value: "https://cachefly.cachefly.net/100mb.test"),
    ServerPreset(name: "Linode Newark 100 MB", value: "https://speedtest.newark.linode.com/100MB-newark.bin")
]
private let uploadServerPresets = [
    ServerPreset(name: "Cloudflare Upload", value: "https://speed.cloudflare.com/__up"),
    ServerPreset(name: "Postman Echo", value: "https://postman-echo.com/put")
]

@main
struct NetworkWatchApp: App {
    @StateObject private var monitor = NetworkMonitor()

    var body: some Scene {
        WindowGroup("Network Watch") {
            ContentView()
                .environmentObject(monitor)
                .frame(minWidth: 860, minHeight: 580)
                .onAppear {
                    monitor.start()
                }
        }
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            MenuBarView()
                .environmentObject(monitor)
        } label: {
            Image(systemName: monitor.menuBarIcon)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var monitor: NetworkMonitor
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            header
            TabView {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        overviewSection
                        networkWatchPeersSection
                        eventsSection
                    }
                    .padding(22)
                }
                .tabItem {
                    Label("Overview", systemImage: "square.grid.2x2")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        statusStrip
                        macConnectionSection
                        speedSection
                        speedTestSection
                        pingSection
                        tracerouteSection
                        targetsSection
                    }
                    .padding(22)
                }
                .tabItem {
                    Label("Mac", systemImage: "desktopcomputer")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        unifiSummarySection
                        unifiSection
                    }
                    .padding(22)
                }
                .tabItem {
                    Label("UniFi", systemImage: "network")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        logViewerSection
                    }
                    .padding(22)
                }
                .tabItem {
                    Label("Logs", systemImage: "doc.text.magnifyingglass")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        unifiConnectionSettingsSection
                        settingsSection
                        overviewSettingsSection
                        targetsSection
                    }
                    .padding(22)
                }
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.02, blue: 0.15),
                    Color(red: 0.14, green: 0.04, blue: 0.34),
                    Color(red: 0.31, green: 0.11, blue: 0.52)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: monitor.isOnline ? "network" : "wifi.exclamationmark")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(monitor.isOnline ? .green : .red)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("Network Watch")
                        .font(.system(size: 25, weight: .bold))
                    Text("v\(monitor.appVersionText)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Text(monitor.statusLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                monitor.openLogFolder()
            } label: {
                Label("Logs", systemImage: "folder")
            }
            .buttonStyle(.bordered)

            Button {
                monitor.testAlertSound()
            } label: {
                Label("Sound", systemImage: "speaker.wave.2")
            }
            .buttonStyle(.bordered)

            Button {
                monitor.resetOutageState()
            } label: {
                Label("Clear Alert", systemImage: "checkmark.circle")
            }
            .buttonStyle(.borderedProminent)
            .disabled(monitor.isOnline)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(.ultraThinMaterial)
    }

    private var overviewSection: some View {
        SectionPanel(title: "Overview", icon: "square.grid.2x2") {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(monitor.overviewWidgetSections) { section in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(section.title)
                            .font(.headline)
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12, alignment: .top)], spacing: 12) {
                            ForEach(section.widgets.filter { !$0.isWide }) { widget in
                                overviewWidgetView(widget)
                            }
                        }

                        ForEach(section.widgets.filter(\.isWide)) { widget in
                            overviewWidgetView(widget)
                        }
                    }
                }
            }
        }
    }

    private var networkWatchPeersSection: some View {
        SectionPanel(title: "Network Watch Devices", icon: "desktopcomputer.and.macbook") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(
                        monitor.networkWatchPeerDiscoveryEnabled ? "Discovery enabled" : "Discovery disabled",
                        systemImage: monitor.networkWatchPeerDiscoveryEnabled ? "checkmark.circle" : "pause.circle"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(monitor.networkWatchPeerDiscoveryEnabled ? .green : .secondary)
                    Spacer()
                    Text("Sharing: \(monitor.networkWatchSharingEnabled ? "This Mac is visible" : "This Mac is private")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if monitor.networkWatchPeers.isEmpty {
                    Text(monitor.networkWatchPeerDiscoveryEnabled ? "No other Network Watch devices found on the LAN yet." : "Enable discovery in Settings to find other Network Watch devices.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(monitor.networkWatchPeers) { peer in
                            NetworkWatchPeerCard(peer: peer)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func overviewWidgetView(_ widget: OverviewWidget) -> some View {
        switch widget.kind {
        case .metric:
            MetricTile(
                title: widget.title,
                value: widget.value,
                detail: widget.detail,
                color: widget.color,
                icon: widget.icon
            )
        case .macThroughput:
            ThroughputChart(
                samples: Array(monitor.samples.suffix(90)),
                maxBytesPerSecond: monitor.maxRecentSpeed
            )
        case .routerThroughput:
            RouterThroughputChart(
                samples: Array(monitor.unifiSamples.suffix(180)),
                maxBytesPerSecond: monitor.maxRecentUniFiSpeed
            )
            .disabled(!monitor.unifiConnected)
            .opacity(monitor.unifiConnected ? 1 : 0.55)
        case .routerPingHistory:
            RouterPingHistoryChart(samples: Array(monitor.unifiSamples.suffix(180)))
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.55)
        case .macSpeedTest:
            ActionWidget(
                title: "Mac Speed Test",
                value: monitor.fullSpeedDownloadText,
                detail: monitor.localSpeedTestVisualizationText,
                icon: "desktopcomputer.and.arrow.down",
                color: .blue,
                buttonTitle: "Run Mac Test",
                buttonIcon: "play.circle",
                isRunning: monitor.speedTestInProgress,
                disabled: monitor.speedTestInProgress,
                action: { monitor.runFullSpeedTestNow() }
            )
        case .routerSpeedTest:
            ActionWidget(
                title: "Router Speed Test",
                value: monitor.unifiSpeedTestText,
                detail: monitor.unifiSpeedTestDetailText,
                icon: "router",
                color: .purple,
                buttonTitle: "Run Router Test",
                buttonIcon: "play.circle",
                isRunning: monitor.unifiSpeedTestInProgress,
                disabled: !monitor.unifiConnected || monitor.unifiSpeedTestInProgress,
                action: { monitor.runUniFiSpeedTest() }
            )
        }
    }

    private var statusStrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12, alignment: .top)], spacing: 12) {
            MetricTile(
                title: "Connection",
                value: monitor.isOnline ? monitor.macConnectionSummaryText : monitor.macInternetStatusText,
                detail: monitor.macConnectionDetailText,
                color: monitor.isOnline ? .green : .red,
                icon: monitor.isOnline ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"
            )

            MetricTile(
                title: "Live RTT",
                value: monitor.lastPingText,
                detail: monitor.lastPingDetailText,
                color: monitor.pingColor,
                icon: "dot.radiowaves.left.and.right"
            )

            MetricTile(
                title: "Download",
                value: monitor.downloadText,
                detail: monitor.downloadDetailText,
                color: .blue,
                icon: "arrow.down.circle.fill"
            )

            MetricTile(
                title: "Upload",
                value: monitor.uploadText,
                detail: "Current upload throughput",
                color: .orange,
                icon: "arrow.up.circle.fill"
            )
        }
    }

    private var speedSection: some View {
        SectionPanel(title: "Network Speed", icon: "speedometer") {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 12) {
                    PingGauge(title: "Download Now", value: monitor.downloadText, color: .blue)
                    PingGauge(title: "Upload Now", value: monitor.uploadText, color: .orange)
                    PingGauge(title: "60s Avg Down", value: monitor.averageDownloadText, color: .teal)
                    PingGauge(title: "60s Peak Down", value: monitor.peakDownloadText, color: .indigo)
                    PingGauge(title: "Mac Link", value: monitor.macLinkSpeedText, color: .green)
                    PingGauge(title: "Mac Type", value: monitor.macConnectionTypeText, color: .mint)
                    PingGauge(title: "Full Down Data", value: monitor.fullLoadDataText, color: .purple)
                    PingGauge(title: "Full Up Data", value: monitor.fullUploadDataText, color: .pink)
                }

                ThroughputChart(
                    samples: Array(monitor.samples.suffix(90)),
                    maxBytesPerSecond: monitor.maxRecentSpeed
                )

                HStack(spacing: 16) {
                    Toggle(
                        "Full download constantly",
                        isOn: Binding(
                            get: { monitor.fullSpeedModeEnabled },
                            set: { monitor.setFullSpeedMode($0) }
                        )
                    )
                    .toggleStyle(.switch)

                    Toggle(
                        "Full upload constantly",
                        isOn: Binding(
                            get: { monitor.fullUploadModeEnabled },
                            set: { monitor.setFullUploadMode($0) }
                        )
                    )
                    .toggleStyle(.switch)

                    Label(monitor.fullSpeedModeText, systemImage: monitor.fullSpeedModeEnabled ? "bolt.fill" : "leaf")
                        .foregroundStyle(monitor.fullSpeedModeEnabled ? .orange : .green)

                    Spacer()

                    Label("Scale \(monitor.chartScaleText)", systemImage: "ruler")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }
        }
    }

    private var macConnectionSection: some View {
        SectionPanel(title: "Mac Connection", icon: monitor.macInterfaceInfo.icon) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)], spacing: 12) {
                RouterInfoCard(title: "Active Link", rows: monitor.macConnectionPrimaryRows)
                RouterInfoCard(title: "Wi-Fi Details", rows: monitor.macConnectionWiFiRows)
                RouterInfoCard(title: "Network Details", rows: monitor.macConnectionNetworkRows)
            }
        }
    }

    private var targetsSection: some View {
        SectionPanel(title: "Targets Used", icon: "point.topleft.down.curvedto.point.bottomright.up") {
            VStack(alignment: .leading, spacing: 10) {
                TargetRow(
                    title: "Ping and outage checks",
                    primary: monitor.pingTargetDisplayText,
                    secondary: monitor.pingResolvedDisplayText,
                    icon: "dot.radiowaves.left.and.right"
                )

                TargetRow(
                    title: "Download benchmark seed",
                    primary: monitor.speedTestURLDisplayText,
                    secondary: "\(monitor.speedTestResolvedDisplayText). Full download fans out across presets.",
                    icon: "bolt.horizontal.circle"
                )

                TargetRow(
                    title: "Low monitor speed",
                    primary: "Metered 2+ Mbps down and up",
                    secondary: "Uses the selected download and upload endpoints while full-load mode is off.",
                    icon: "network"
                )
            }
        }
    }

    private var unifiSummarySection: some View {
        SectionPanel(title: "Router", icon: "router") {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12, alignment: .top)], spacing: 12) {
                    MetricTile(
                        title: "UniFi",
                        value: monitor.unifiConnectionText,
                        detail: monitor.unifiStatusText,
                        color: monitor.unifiConnected ? .green : .secondary,
                        icon: monitor.unifiConnected ? "checkmark.circle.fill" : "network"
                    )
                    MetricTile(
                        title: "WAN",
                        value: monitor.unifiWanText,
                        detail: monitor.unifiWanDetailText,
                        color: monitor.unifiConnected ? .blue : .secondary,
                        icon: "globe"
                    )
                    MetricTile(
                        title: "Clients",
                        value: monitor.unifiClientsText,
                        detail: monitor.unifiDevicesText,
                        color: monitor.unifiConnected ? .teal : .secondary,
                        icon: "desktopcomputer"
                    )
                    MetricTile(
                        title: "Router Test",
                        value: monitor.unifiSpeedTestText,
                        detail: monitor.unifiSpeedTestDetailText,
                        color: monitor.unifiConnected ? .purple : .secondary,
                        icon: "speedometer"
                    )
                    MetricTile(
                        title: "Router Down",
                        value: monitor.unifiLiveDownloadText,
                        detail: "WAN receive rate",
                        color: monitor.unifiConnected ? .blue : .secondary,
                        icon: "arrow.down.forward.circle"
                    )
                    MetricTile(
                        title: "Router Up",
                        value: monitor.unifiLiveUploadText,
                        detail: "WAN transmit rate",
                        color: monitor.unifiConnected ? .orange : .secondary,
                        icon: "arrow.up.forward.circle"
                    )
                    MetricTile(
                        title: "Router Ping",
                        value: monitor.unifiLatencyText,
                        detail: monitor.unifiUptimeText,
                        color: monitor.unifiConnected ? .green : .secondary,
                        icon: "timer"
                    )
                }
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.55)

                RouterThroughputChart(
                    samples: Array(monitor.unifiSamples.suffix(120)),
                    maxBytesPerSecond: monitor.maxRecentUniFiSpeed
                )
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.55)

                LatencyAnalysisPanel(analysis: monitor.unifiLatencyAnalysis)
                    .disabled(!monitor.unifiConnected)
                    .opacity(monitor.unifiConnected ? 1 : 0.55)

                ClientBandwidthSharePanel(
                    clients: monitor.unifiBandwidthClients,
                    totalDownloadBytesPerSecond: monitor.unifiClientTotalDownloadBytesPerSecond,
                    totalUploadBytesPerSecond: monitor.unifiClientTotalUploadBytesPerSecond
                )
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.55)

                HStack(spacing: 12) {
                    Button {
                        monitor.refreshUniFiStatus()
                    } label: {
                        Label("Refresh Router", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!monitor.unifiConnected || monitor.unifiConnecting)

                    Button {
                        monitor.runUniFiSpeedTest()
                    } label: {
                        Label("Run Router Speed Test", systemImage: "play.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!monitor.unifiConnected || monitor.unifiSpeedTestInProgress || monitor.unifiConnecting)

                    if monitor.unifiSpeedTestInProgress {
                        ProgressView()
                            .controlSize(.small)
                    }

                    Spacer()
                }
            }
        }
    }

    private var unifiSection: some View {
        SectionPanel(title: "UniFi Dream Machine", icon: "network") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Button {
                        monitor.refreshUniFiStatus()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!monitor.unifiConnected || monitor.unifiConnecting)

                    Button {
                        monitor.disconnectUniFi()
                    } label: {
                        Label("Disconnect", systemImage: "xmark.circle")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!monitor.unifiConnected && !monitor.unifiConnecting)

                    Spacer()

                    Label(monitor.unifiStatusText, systemImage: monitor.unifiConnected ? "checkmark.circle" : "info.circle")
                        .font(.caption)
                        .foregroundStyle(monitor.unifiConnected ? .green : .secondary)
                }

                if monitor.unifiConnecting {
                    ProgressView(value: monitor.unifiSpeedTestInProgress ? nil : 0.35)
                        .progressViewStyle(.linear)
                }

                if let unifiErrorText = monitor.unifiErrorText {
                    Label(unifiErrorText, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12, alignment: .top)], spacing: 12) {
                    PingGauge(title: "Connection", value: monitor.unifiConnectionText, color: monitor.unifiConnected ? .green : .secondary)
                    PingGauge(title: "WAN", value: monitor.unifiWanText, color: .blue)
                    PingGauge(title: "Health", value: monitor.unifiHealthText, color: monitor.unifiHealthColor)
                    PingGauge(title: "WAN Down", value: monitor.unifiLiveDownloadText, color: .blue)
                    PingGauge(title: "WAN Up", value: monitor.unifiLiveUploadText, color: .orange)
                    PingGauge(title: "Latency", value: monitor.unifiLatencyText, color: .green)
                    PingGauge(title: "Clients", value: monitor.unifiClientsText, color: .teal)
                    PingGauge(title: "Devices", value: monitor.unifiDevicesShortText, color: .indigo)
                    PingGauge(title: "Uptime", value: monitor.unifiUptimeShortText, color: .mint)
                    PingGauge(title: "Speed Test", value: monitor.unifiSpeedTestText, color: .purple)
                }
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.48)

                SpeedTestBars(
                    title: "Router Speed Test",
                    downloadMbps: monitor.unifiRouterSpeedTestDownloadMbps,
                    uploadMbps: monitor.unifiRouterSpeedTestUploadMbps,
                    subtitle: monitor.unifiSpeedTestDetailText
                )
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.48)

                RouterThroughputChart(
                    samples: Array(monitor.unifiSamples.suffix(180)),
                    maxBytesPerSecond: monitor.maxRecentUniFiSpeed
                )
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.48)

                RouterPingHistoryChart(samples: Array(monitor.unifiSamples.suffix(180)))
                    .disabled(!monitor.unifiConnected)
                    .opacity(monitor.unifiConnected ? 1 : 0.48)

                LatencyAnalysisPanel(analysis: monitor.unifiLatencyAnalysis)
                    .disabled(!monitor.unifiConnected)
                    .opacity(monitor.unifiConnected ? 1 : 0.48)

                ClientBandwidthSharePanel(
                    clients: monitor.unifiBandwidthClients,
                    totalDownloadBytesPerSecond: monitor.unifiClientTotalDownloadBytesPerSecond,
                    totalUploadBytesPerSecond: monitor.unifiClientTotalUploadBytesPerSecond
                )
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.48)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12, alignment: .top)], spacing: 12) {
                    RouterInfoCard(title: "Gateway", rows: monitor.unifiGatewayRows)
                    RouterInfoCard(title: "WAN Details", rows: monitor.unifiWanRows)
                    RouterInfoCard(title: "Traffic", rows: monitor.unifiTrafficRows)
                    RouterInfoCard(title: "Clients", rows: monitor.unifiClientRows)
                    RouterInfoCard(title: "Infrastructure", rows: monitor.unifiInfrastructureRows)
                }
                .disabled(!monitor.unifiConnected)
                .opacity(monitor.unifiConnected ? 1 : 0.48)

                if !monitor.unifiInfrastructureDevices.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("UniFi Devices", systemImage: "network")
                            .font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)], spacing: 12) {
                            ForEach(monitor.unifiInfrastructureDevices) { device in
                                UniFiDeviceCard(device: device)
                            }
                        }
                    }
                    .disabled(!monitor.unifiConnected)
                    .opacity(monitor.unifiConnected ? 1 : 0.48)
                }

                if !monitor.unifiTopClients.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Top Clients", systemImage: "list.number")
                            .font(.headline)
                        ForEach(monitor.unifiTopClients) { client in
                            HStack(spacing: 12) {
                                Image(systemName: client.icon)
                                    .foregroundStyle(.blue)
                                    .frame(width: 20)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(client.name)
                                        .font(.callout.weight(.medium))
                                    Text(client.detail)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(client.trafficText)
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .glassSurface()
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        monitor.runUniFiSpeedTest()
                    } label: {
                        Label("Run Router Speed Test", systemImage: "speedometer")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!monitor.unifiConnected || monitor.unifiSpeedTestInProgress || monitor.unifiConnecting)

                    Text(monitor.unifiSpeedTestDetailText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()
                }

                Text("API: \(monitor.unifiAPIPathText)")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                if !monitor.recentUniFiSpeedTestRows.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Recent Router Speed Tests", systemImage: "clock.arrow.circlepath")
                            .font(.headline)
                        ForEach(monitor.recentUniFiSpeedTestRows) { speed in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(speed.summaryText)
                                        .font(.callout.weight(.semibold))
                                    Text(speed.detailText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Text(speed.ranAtText)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .glassSurface()
                        }
                    }
                }

                RouterDiagnosticsPanel(
                    target: $monitor.unifiDiagnosticTarget,
                    isRunning: monitor.unifiDiagnosticInProgress,
                    output: monitor.unifiDiagnosticOutput,
                    errorText: monitor.unifiDiagnosticErrorText,
                    runPing: { monitor.runUniFiPing() }
                )

                RouterClientTestPanel(
                    isRunning: monitor.routerClientTestInProgress,
                    result: monitor.routerClientTestResultText,
                    detail: monitor.routerClientTestDetailText,
                    run: { monitor.runRouterClientTest() }
                )
            }
        }
    }

    private var pingSection: some View {
        SectionPanel(title: "Live Ping & Latency", icon: "waveform.path.ecg") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: 12, alignment: .top)], spacing: 12) {
                PingGauge(title: "RTT Now", value: monitor.lastPingText, color: monitor.pingColor)
                PingGauge(title: "10s Avg", value: monitor.averagePingText, color: .teal)
                PingGauge(title: "Jitter", value: monitor.jitterText, color: .purple)
                PingGauge(title: "60s Low", value: monitor.minPingText, color: .green)
                PingGauge(title: "60s High", value: monitor.maxPingText, color: .orange)
                PingGauge(title: "Loss", value: monitor.packetLossText, color: monitor.packetLossColor)
            }

            HStack {
                Label(monitor.pingTargetDisplayText, systemImage: "scope")
                Spacer()
                Label(monitor.lastPingAgeText, systemImage: "clock")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Picker("Preset", selection: $monitor.selectedPingPresetValue) {
                        ForEach(pingServerPresets) { preset in
                            Text(preset.name).tag(preset.value)
                        }
                    }
                    .frame(maxWidth: 220)

                    Button {
                        monitor.addSelectedPingPreset()
                    } label: {
                        Label("Add", systemImage: "plus.circle")
                    }
                    .buttonStyle(.bordered)

                    TextField("Custom host or IP", text: $monitor.customPingTargetInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)

                    Button {
                        monitor.addCustomPingTarget()
                    } label: {
                        Label("Add Custom", systemImage: "plus")
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                VStack(spacing: 8) {
                    ForEach(monitor.pingTargets) { target in
                        PingServerRow(
                            target: target,
                            isPrimary: target.host == monitor.pingHost,
                            setPrimary: { monitor.setPrimaryPingTarget(target.id) },
                            remove: { monitor.removePingTarget(target.id) }
                        )
                    }
                }
            }
        }
    }

    private var speedTestSection: some View {
        SectionPanel(title: "Speed Benchmarks", icon: "bolt.horizontal.circle") {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12, alignment: .top)], spacing: 12) {
                    PingGauge(title: "Last Benchmark", value: monitor.fullSpeedDownloadText, color: .blue)
                    PingGauge(title: "Direction", value: monitor.lastBenchmarkDirectionText, color: .orange)
                    PingGauge(title: "Test Data", value: monitor.lastSpeedTestDataText, color: .indigo)
                    PingGauge(title: "Duration", value: monitor.lastSpeedTestDurationText, color: .teal)
                    PingGauge(title: "Streams", value: monitor.benchmarkStreamsText, color: .purple)
                }

                if monitor.speedTestInProgress {
                    ProgressView(value: monitor.speedTestProgress)
                        .progressViewStyle(.linear)
                }

                SpeedTestBars(
                    title: "Mac Speed Test",
                    downloadMbps: monitor.localSpeedTestDownloadMbps,
                    uploadMbps: monitor.localSpeedTestUploadMbps,
                    subtitle: monitor.localSpeedTestVisualizationText
                )

                HStack(spacing: 16) {
                    Picker("Download", selection: $monitor.selectedSpeedPresetValue) {
                        ForEach(speedServerPresets) { preset in
                            Text(preset.name).tag(preset.value)
                        }
                    }
                    .frame(maxWidth: 250)

                    Button {
                        monitor.useSelectedSpeedPreset()
                    } label: {
                        Label("Use Preset", systemImage: "server.rack")
                    }
                    .buttonStyle(.bordered)

                    TextField("Custom speed-test URL", text: $monitor.customSpeedTestURLInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 300)

                    Button {
                        monitor.useCustomSpeedTestURL()
                    } label: {
                        Label("Use URL", systemImage: "link")
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                HStack(spacing: 16) {
                    Picker("Upload", selection: $monitor.selectedUploadPresetValue) {
                        ForEach(uploadServerPresets) { preset in
                            Text(preset.name).tag(preset.value)
                        }
                    }
                    .frame(maxWidth: 250)

                    Button {
                        monitor.useSelectedUploadPreset()
                    } label: {
                        Label("Use Preset", systemImage: "server.rack")
                    }
                    .buttonStyle(.bordered)

                    TextField("Custom upload-test URL", text: $monitor.customUploadTestURLInput)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 300)

                    Button {
                        monitor.useCustomUploadTestURL()
                    } label: {
                        Label("Use URL", systemImage: "link")
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }

                HStack(spacing: 16) {
                    Stepper("Streams: \(monitor.benchmarkStreamCount)", value: $monitor.benchmarkStreamCount, in: 1...maximumBenchmarkStreams)
                        .frame(maxWidth: 160)

                    Button {
                        monitor.runFullSpeedTestNow()
                    } label: {
                        Label("Run Download Benchmark", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(monitor.speedTestInProgress)

                    Button {
                        monitor.runUploadBenchmarkNow()
                    } label: {
                        Label("Run Upload Benchmark", systemImage: "arrow.up.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(monitor.speedTestInProgress)

                    Text(monitor.speedTestScheduleText)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Spacer()
                }

                Text("Download server: \(monitor.speedTestURLDisplayText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                Text("Upload server: \(monitor.uploadTestURLDisplayText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)

                if let speedTestErrorText = monitor.speedTestErrorText {
                    Label(speedTestErrorText, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }
            }
        }
    }

    private var tracerouteSection: some View {
        SectionPanel(title: "Traceroute", icon: "point.3.connected.trianglepath.dotted") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Text("Target")
                    TextField("Host or IP", text: $monitor.tracerouteTarget)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 280)

                    Button {
                        monitor.usePingTargetForTraceroute()
                    } label: {
                        Label("Use Ping Target", systemImage: "scope")
                    }
                    .buttonStyle(.bordered)

                    Button {
                        monitor.runTraceroute()
                    } label: {
                        Label("Run Traceroute", systemImage: "play.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(monitor.tracerouteInProgress)

                    Spacer()
                }

                if monitor.tracerouteInProgress {
                    ProgressView()
                        .progressViewStyle(.linear)
                }

                HStack {
                    Label(monitor.tracerouteStatusText, systemImage: monitor.tracerouteInProgress ? "timer" : "checkmark.circle")
                    Spacer()
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if let tracerouteErrorText = monitor.tracerouteErrorText {
                    Label(tracerouteErrorText, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .font(.caption)
                }

                ScrollView {
                    Text(monitor.tracerouteOutputText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(minHeight: 120, maxHeight: 220)
                .glassSurface()
            }
        }
    }

    private var eventsSection: some View {
        SectionPanel(title: "Recent Events", icon: "list.bullet.rectangle") {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Recent events", selection: $monitor.recentEventsFilter) {
                    ForEach(RecentEventsFilter.allCases) { filter in
                        Text(filter.label).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)

                HStack {
                    Text("\(monitor.filteredEvents.count) events in this view")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Full log: events.log")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                if monitor.filteredEvents.isEmpty {
                    Text("No drops or errors logged in this session.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(monitor.filteredEvents) { event in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: event.kind.icon)
                                        .foregroundStyle(event.kind.color)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(event.source.label)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(event.source.color)
                                            Text(event.message)
                                                .font(.callout)
                                                .textSelection(.enabled)
                                        }
                                        Text(event.date.formatted(date: .abbreviated, time: .standard))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(10)
                                .glassSurface()
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: 360)
                }
            }
        }
    }

    private var unifiConnectionSettingsSection: some View {
        SectionPanel(title: "UniFi Connection", icon: "router") {
            VStack(alignment: .leading, spacing: 14) {
                SettingsGroupCard(title: "Console", subtitle: "Connect Network Watch to your UniFi controller.", icon: "router") {
                    SettingsRow(title: "Saved device", detail: "Load a saved UniFi profile.") {
                        Picker("Saved device", selection: $monitor.selectedUniFiProfileID) {
                            Text("Current entries").tag("")
                            ForEach(monitor.savedUniFiProfiles) { profile in
                                Text(profile.name).tag(profile.id)
                            }
                        }
                        .labelsHidden()
                        .onChange(of: monitor.selectedUniFiProfileID) { _, _ in
                            monitor.selectSavedUniFiProfile()
                        }
                    }
                    SettingsRow(title: "Console URL", detail: "Usually your UDM Pro LAN address.") {
                        TextField("https://192.168.1.1", text: $monitor.unifiConsoleURLInput)
                            .textFieldStyle(.roundedBorder)
                    }
                    SettingsRow(title: "Username", detail: "Local UniFi account username.") {
                        TextField("admin", text: $monitor.unifiUsernameInput)
                            .textFieldStyle(.roundedBorder)
                    }
                    SettingsRow(title: "Password", detail: "Stored only if Save credentials is enabled.") {
                        HStack(spacing: 8) {
                            if monitor.showUniFiPassword {
                                TextField("Password", text: $monitor.unifiPasswordInput)
                                    .textFieldStyle(.roundedBorder)
                            } else {
                                SecureField("Password", text: $monitor.unifiPasswordInput)
                                    .textFieldStyle(.roundedBorder)
                            }
                            Toggle("", isOn: $monitor.showUniFiPassword)
                                .labelsHidden()
                                .help("Show password")
                        }
                    }
                    SettingsRow(title: "Connect by default", detail: "Automatically reconnect until connected unless you manually disconnect.") {
                        Toggle("", isOn: $monitor.autoConnectUniFi)
                            .labelsHidden()
                            .onChange(of: monitor.autoConnectUniFi) { _, _ in
                                monitor.updateUniFiAutoConnectSetting()
                            }
                    }
                    SettingsRow(title: "Save credentials", detail: "Allow this profile to be saved locally.") {
                        Toggle("", isOn: $monitor.saveUniFiCredentials)
                            .labelsHidden()
                    }
                }

                SettingsGroupCard(title: "Advanced UniFi", subtitle: "Optional fields for non-default sites or API-key access.", icon: "slider.horizontal.3") {
                    SettingsRow(title: "Show advanced fields", detail: "Reveal site and API key fields.") {
                        Toggle("", isOn: $monitor.showAdvancedUniFiFields)
                            .labelsHidden()
                    }
                    if monitor.showAdvancedUniFiFields {
                        SettingsRow(title: "Site", detail: "Use default unless your UniFi site is named differently.") {
                            TextField("default", text: $monitor.unifiSiteInput)
                                .textFieldStyle(.roundedBorder)
                        }
                        SettingsRow(title: "API key", detail: "Optional official UniFi API key.") {
                            SecureField("Optional", text: $monitor.unifiAPIKeyInput)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                }

                SettingsGroupCard(title: "Connection Actions", subtitle: monitor.unifiStatusText, icon: monitor.unifiConnected ? "checkmark.circle" : "info.circle") {
                    HStack(spacing: 10) {
                        Button {
                            monitor.connectUniFi()
                        } label: {
                            Label("Connect", systemImage: "link")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(monitor.unifiConnecting)

                        Button {
                            monitor.disconnectUniFi()
                        } label: {
                            Label("Disconnect", systemImage: "xmark.circle")
                        }
                        .buttonStyle(.bordered)
                        .disabled(!monitor.unifiConnected && !monitor.unifiConnecting)

                        Button {
                            monitor.saveUniFiCredentialsNow()
                        } label: {
                            Label("Save Device", systemImage: "key")
                        }
                        .buttonStyle(.bordered)
                        .disabled(!monitor.saveUniFiCredentials)

                        Button {
                            monitor.forgetUniFiCredentials()
                        } label: {
                            Label("Forget All", systemImage: "trash")
                        }
                        .buttonStyle(.bordered)

                        Spacer()
                    }

                    if let unifiErrorText = monitor.unifiErrorText {
                        Label(unifiErrorText, systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private var overviewSettingsSection: some View {
        SectionPanel(title: "Overview Widgets", icon: "square.grid.2x2") {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(monitor.orderedOverviewWidgets) { widget in
                    HStack(spacing: 12) {
                        Toggle(isOn: Binding(
                            get: { monitor.overviewWidgetIDs.contains(widget.id) },
                            set: { monitor.setOverviewWidget(widget.id, enabled: $0) }
                        )) {
                            Label(widget.title, systemImage: widget.icon)
                        }
                        .toggleStyle(.switch)

                        Text(widget.section)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 64, alignment: .leading)

                        Spacer()

                        Button {
                            monitor.moveOverviewWidget(widget.id, offset: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                        }
                        .buttonStyle(.bordered)
                        .help("Move widget up")

                        Button {
                            monitor.moveOverviewWidget(widget.id, offset: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .buttonStyle(.bordered)
                        .help("Move widget down")
                    }
                    .padding(10)
                    .glassSurface()
                }
            }
        }
    }

    private var settingsSection: some View {
        SectionPanel(title: "App Settings", icon: "slider.horizontal.3") {
            VStack(alignment: .leading, spacing: 14) {
                SettingsGroupCard(title: "Monitoring", subtitle: "Choose the primary internet target and local sampling behavior.", icon: "scope") {
                    SettingsRow(title: "Primary ping target", detail: "Used for Mac internet status and high-ping alerts.") {
                        HStack(spacing: 8) {
                            TextField("Host", text: $monitor.pingHost)
                                .textFieldStyle(.roundedBorder)
                            Button {
                                monitor.applySettings()
                            } label: {
                                Label("Apply", systemImage: "checkmark.circle")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    SettingsRow(title: "Sampling", detail: "Router refresh and local network throughput run continuously.") {
                        VStack(alignment: .trailing, spacing: 4) {
                            Label("Router live 0.5s", systemImage: "arrow.clockwise")
                            Label("Inventory 5s", systemImage: "list.bullet")
                            Label("Local 1s", systemImage: "timer")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }

                SettingsGroupCard(title: "Mac Notifications", subtitle: "macOS alerts for this Mac's internet status.", icon: "desktopcomputer") {
                    SettingsRow(title: "Internet outage", detail: "Notify when verified internet loss lasts at least 5 seconds.") {
                        Toggle("", isOn: $monitor.alertOnOutage).labelsHidden()
                    }
                    SettingsRow(title: "High ping", detail: "Notify when the primary target exceeds the threshold.") {
                        Toggle("", isOn: $monitor.alertOnHighPing).labelsHidden()
                    }
                    SettingsRow(title: "Alert sounds", detail: "Play a sound with macOS notifications.") {
                        HStack(spacing: 8) {
                            Toggle("", isOn: $monitor.alertSoundsEnabled).labelsHidden()
                            Button {
                                monitor.testAlertSound()
                            } label: {
                                Label("Test", systemImage: "speaker.wave.2")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    SettingsRow(title: "High ping threshold", detail: "Mac ping warning level.") {
                        Stepper("\(Int(monitor.highPingThreshold)) ms", value: $monitor.highPingThreshold, in: 50...2000, step: 25)
                    }
                }

                SettingsGroupCard(title: "Router Notifications", subtitle: "macOS alerts for UniFi WAN and router latency.", icon: "router") {
                    SettingsRow(title: "Internet loss", detail: "Notify when UniFi reports WAN trouble.") {
                        Toggle("", isOn: $monitor.alertOnRouterInternetLoss).labelsHidden()
                    }
                    SettingsRow(title: "High ping", detail: "Notify when router latency exceeds the threshold.") {
                        Toggle("", isOn: $monitor.alertOnRouterHighPing).labelsHidden()
                    }
                    SettingsRow(title: "Zero throughput", detail: "Notify when router WAN throughput is 0.0 for the selected duration.") {
                        Toggle("", isOn: $monitor.alertOnRouterZeroThroughput).labelsHidden()
                    }
                    SettingsRow(title: "Router high ping threshold", detail: "Router warning level.") {
                        Stepper("\(Int(monitor.routerHighPingThreshold)) ms", value: $monitor.routerHighPingThreshold, in: 50...2000, step: 25)
                    }
                    SettingsRow(title: "Zero throughput delay", detail: "How long 0.0 throughput must persist before alerting.") {
                        Stepper("\(Int(monitor.routerZeroThroughputSeconds))s", value: $monitor.routerZeroThroughputSeconds, in: 3...60, step: 1)
                    }
                }

                SettingsGroupCard(title: "Discord", subtitle: "Choose exactly which events are sent to your webhook.", icon: "number") {
                    SettingsRow(title: "Webhook URL", detail: "Stored locally and used only for selected Discord alerts.") {
                        HStack(spacing: 8) {
                            SecureField("https://discord.com/api/webhooks/...", text: $monitor.discordWebhookURLString)
                                .textFieldStyle(.roundedBorder)
                            Button {
                                monitor.testDiscordWebhook()
                            } label: {
                                Label("Test", systemImage: "paperplane")
                            }
                            .buttonStyle(.bordered)
                            .disabled(monitor.discordWebhookURLString.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    SettingsRow(title: "Mac events", detail: "Internet outage, restored, and high-ping messages.") {
                        VStack(alignment: .trailing, spacing: 6) {
                            Toggle("Outage", isOn: $monitor.discordOnMacOutage)
                            Toggle("Restored", isOn: $monitor.discordOnMacRestored)
                            Toggle("High ping", isOn: $monitor.discordOnMacHighPing)
                        }
                    }
                    SettingsRow(title: "Router events", detail: "WAN loss, high ping, and zero-throughput messages.") {
                        VStack(alignment: .trailing, spacing: 6) {
                            Toggle("WAN loss", isOn: $monitor.discordOnRouterInternetLoss)
                            Toggle("High ping", isOn: $monitor.discordOnRouterHighPing)
                            Toggle("Zero throughput", isOn: $monitor.discordOnRouterZeroThroughput)
                        }
                    }
                    Text(monitor.discordWebhookStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                SettingsGroupCard(title: "LAN Dashboard", subtitle: "Expose the browser dashboard and optional peer discovery on your LAN.", icon: "safari") {
                    SettingsRow(title: "Web dashboard", detail: "Start or stop the LAN web server.") {
                        Toggle("", isOn: Binding(
                            get: { monitor.webServerEnabled },
                            set: { monitor.setWebServerEnabled($0) }
                        ))
                        .labelsHidden()
                    }
                    SettingsRow(title: "Dashboard port", detail: "Use a fixed local port for browser access.") {
                        Stepper("\(monitor.webServerPort)", value: Binding(
                            get: { monitor.webServerPort },
                            set: { monitor.setWebServerPort($0) }
                        ), in: 1024...65535, step: 1)
                    }
                    SettingsRow(title: "Share this Mac", detail: "Advertise this Network Watch instance to peers.") {
                        Toggle("", isOn: Binding(
                            get: { monitor.networkWatchSharingEnabled },
                            set: { monitor.setNetworkWatchSharingEnabled($0) }
                        ))
                        .labelsHidden()
                        .disabled(!monitor.webServerEnabled)
                    }
                    SettingsRow(title: "Discover peers", detail: "Find other Network Watch devices on the LAN.") {
                        Toggle("", isOn: Binding(
                            get: { monitor.networkWatchPeerDiscoveryEnabled },
                            set: { monitor.setNetworkWatchPeerDiscoveryEnabled($0) }
                        ))
                        .labelsHidden()
                    }
                    SettingsRow(title: "Open dashboard", detail: monitor.webServerStatusText) {
                        Button {
                            monitor.openWebDashboard()
                        } label: {
                            Label("Open", systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(.bordered)
                        .disabled(!monitor.webServerEnabled)
                    }
                }

                SettingsGroupCard(title: "Logs", subtitle: "Local files used for troubleshooting and history.", icon: "folder") {
                    SettingsRow(title: "Log folder", detail: monitor.logFolder.path) {
                        Button {
                            monitor.openLogFolder()
                        } label: {
                            Label("Open", systemImage: "folder")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                SettingsChangeObserver(monitor: monitor)
            }
        }
    }

    private var logViewerSection: some View {
        SectionPanel(title: "Logs", icon: "doc.text.magnifyingglass") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Picker("Log", selection: $monitor.selectedLogName) {
                        ForEach(monitor.logFileOptions, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .frame(maxWidth: 260)

                    Picker("View", selection: $monitor.logViewerMode) {
                        ForEach(LogViewerMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 320)

                    Button {
                        monitor.refreshLogViewer()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent)

                    Button {
                        monitor.openLogFolder()
                    } label: {
                        Label("Open Folder", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)

                    Spacer()

                    Text(monitor.logViewerStatusText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let logViewerErrorText = monitor.logViewerErrorText {
                    Label(logViewerErrorText, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                ScrollView {
                    if monitor.logViewerItems.isEmpty {
                        Text("Select a log and press Refresh.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    } else if monitor.logViewerMode == .timeline {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(monitor.logViewerTimelineGroups) { group in
                                LogTimelineGroupView(group: group)
                            }
                        }
                        .padding(8)
                    } else if monitor.logViewerMode == .summary {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(monitor.logViewerSummaryGroups) { group in
                                LogSummaryGroupView(group: group)
                            }
                        }
                        .padding(8)
                    } else {
                        LazyVStack(alignment: .leading, spacing: 8) {
                            ForEach(monitor.logViewerItems) { item in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: item.icon)
                                        .foregroundStyle(item.color)
                                        .frame(width: 18)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(item.kind)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(item.color)
                                            Text(item.source)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.secondary)
                                            Spacer()
                                            Text(item.timestamp)
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(item.rawMessage)
                                            .font(.caption)
                                            .textSelection(.enabled)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .padding(10)
                                .glassSurface()
                            }
                        }
                        .padding(8)
                    }
                }
                .frame(minHeight: 320, maxHeight: 520)
                .glassSurface()
            }
        }
    }

    private func barHeight(_ value: Double, max: Double) -> CGFloat {
        guard max > 0 else { return 4 }
        return Swift.max(4, CGFloat(value / max) * 140)
    }
}

struct SettingsChangeObserver: View {
    @ObservedObject var monitor: NetworkMonitor

    var body: some View {
        VStack {
            alertChanges
            discordChanges
        }
        .frame(width: 0, height: 0)
        .hidden()
    }

    private var alertChanges: some View {
        EmptyView()
            .onChange(of: monitor.alertSoundsEnabled) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.alertOnOutage) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.alertOnHighPing) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.highPingThreshold) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.alertOnRouterInternetLoss) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.alertOnRouterHighPing) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.routerHighPingThreshold) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.alertOnRouterZeroThroughput) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.routerZeroThroughputSeconds) { _, _ in monitor.saveAlertSettings() }
    }

    private var discordChanges: some View {
        EmptyView()
            .onChange(of: monitor.discordWebhookURLString) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnMacOutage) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnMacRestored) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnMacHighPing) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnRouterInternetLoss) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnRouterHighPing) { _, _ in monitor.saveAlertSettings() }
            .onChange(of: monitor.discordOnRouterZeroThroughput) { _, _ in monitor.saveAlertSettings() }
    }

}

struct MenuBarView: View {
    @EnvironmentObject private var monitor: NetworkMonitor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                menuHeader
                macPanel
                routerPanel
                bandwidthPanel
                actionsPanel
            }
            .padding(12)
        }
        .frame(width: 460, height: 660)
        .background(Color(red: 0.94, green: 0.97, blue: 1.0))
        .foregroundStyle(MenuColors.text)
    }

    private var menuHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill((monitor.isOnline ? Color.green : Color.red).opacity(0.18))
                    Image(systemName: monitor.menuBarIcon)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(monitor.isOnline ? MenuColors.green : MenuColors.red)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Network Watch")
                        .font(.title3.weight(.bold))
                    Text("v\(monitor.appVersionText)")
                        .font(.caption)
                        .foregroundStyle(MenuColors.muted)
                }

                Spacer()

                MenuStatusPill(
                    text: monitor.macInternetStatusText,
                    color: monitor.isOnline ? .green : .red
                )
            }

            Text(monitor.statusLine)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MenuColors.muted)
                .lineLimit(2)
        }
        .padding(12)
        .menuPanelBackground()
    }

    private var macPanel: some View {
        MenuPanel(title: "Mac Details", icon: monitor.macInterfaceInfo.icon, accent: MenuColors.blue) {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    MenuMetricTile(title: "Ping", value: monitor.lastPingText, color: monitor.pingColor)
                    MenuMetricTile(title: "Loss", value: monitor.packetLossText, color: monitor.packetLossColor)
                }

                MenuThroughputBlock(
                    title: "Mac Throughput",
                    downValue: monitor.downloadText,
                    upValue: monitor.uploadText
                )

                VStack(spacing: 7) {
                    MenuKeyValueRow(label: "Internet", value: monitor.macInternetStatusText, valueColor: monitor.isOnline ? MenuColors.green : MenuColors.red)
                    MenuKeyValueRow(label: "Connection", value: monitor.macConnectionSummaryText, valueColor: MenuColors.text)
                    MenuKeyValueRow(label: "Details", value: monitor.macConnectionDetailText, valueColor: MenuColors.muted)
                    MenuKeyValueRow(label: "Target", value: monitor.pingTargetDisplayText, valueColor: MenuColors.muted)
                }
            }
        }
    }

    private var routerPanel: some View {
        MenuPanel(title: "Router Details", icon: "router", accent: MenuColors.green) {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    MenuMetricTile(title: "WAN", value: monitor.unifiWanText, color: monitor.unifiConnected ? .green : .red)
                    MenuMetricTile(title: "Latency", value: monitor.unifiLatencyText, color: .green)
                }

                MenuThroughputBlock(
                    title: "Router Throughput",
                    downValue: monitor.unifiLiveDownloadText,
                    upValue: monitor.unifiLiveUploadText
                )

                VStack(spacing: 7) {
                    MenuKeyValueRow(label: "UniFi", value: monitor.unifiStatusText, valueColor: monitor.unifiConnected ? MenuColors.green : MenuColors.orange)
                    MenuKeyValueRow(label: "Clients", value: monitor.unifiClientsText, valueColor: MenuColors.teal)
                    MenuKeyValueRow(label: "Likely Cause", value: monitor.unifiLatencyAnalysis.title, valueColor: monitor.unifiLatencyAnalysis.color)
                    MenuKeyValueRow(label: "WAN Detail", value: monitor.unifiWanDetailText, valueColor: MenuColors.muted)
                }
            }
        }
    }

    @ViewBuilder
    private var bandwidthPanel: some View {
        if !monitor.unifiBandwidthClients.isEmpty {
            MenuPanel(title: "Devices Using Bandwidth", icon: "chart.pie.fill", accent: MenuColors.orange) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(monitor.unifiBandwidthClients.prefix(5))) { client in
                        MenuDeviceBandwidthRow(client: client)
                    }
                }
            }
        }
    }

    private var actionsPanel: some View {
        MenuPanel(title: "Actions", icon: "bolt.circle", accent: MenuColors.purple) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Toggle(
                        "Full download",
                        isOn: Binding(
                            get: { monitor.fullSpeedModeEnabled },
                            set: { monitor.setFullSpeedMode($0) }
                        )
                    )
                    Toggle(
                        "Full upload",
                        isOn: Binding(
                            get: { monitor.fullUploadModeEnabled },
                            set: { monitor.setFullUploadMode($0) }
                        )
                    )
                }
                .font(.caption)

                HStack(spacing: 8) {
                    Button("Mac Test") {
                        monitor.runFullSpeedTestNow()
                    }
                    .disabled(monitor.speedTestInProgress)

                    Button("Router Test") {
                        monitor.runUniFiSpeedTest()
                    }
                    .disabled(!monitor.unifiConnected || monitor.unifiSpeedTestInProgress)

                    Button("Logs") {
                        monitor.openLogFolder()
                    }
                }

                HStack(spacing: 8) {
                    Button("Web Dashboard") {
                        monitor.openWebDashboard()
                    }
                    .disabled(!monitor.webServerEnabled)

                    Button("Quit") {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
        }
    }
}

enum MenuColors {
    static let panel = Color(red: 0.985, green: 0.992, blue: 1.0)
    static let panelAlt = Color(red: 0.91, green: 0.95, blue: 1.0)
    static let border = Color(red: 0.58, green: 0.68, blue: 0.80)
    static let text = Color(red: 0.07, green: 0.10, blue: 0.16)
    static let muted = Color(red: 0.27, green: 0.34, blue: 0.43)
    static let blue = Color(red: 0.13, green: 0.42, blue: 0.88)
    static let orange = Color(red: 0.84, green: 0.34, blue: 0.08)
    static let green = Color(red: 0.10, green: 0.55, blue: 0.24)
    static let red = Color(red: 0.78, green: 0.12, blue: 0.12)
    static let teal = Color(red: 0.04, green: 0.48, blue: 0.55)
    static let purple = Color(red: 0.45, green: 0.24, blue: 0.74)
}

struct MenuPanel<Content: View>: View {
    let title: String
    let icon: String
    let accent: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(accent)
                    .frame(width: 4, height: 24)
                Label(title, systemImage: icon)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(MenuColors.text)
                Spacer()
            }
            content
        }
        .padding(12)
        .menuPanelBackground()
    }
}

struct MenuMetricTile: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(MenuColors.muted)
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(9)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .background(MenuColors.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(MenuColors.border.opacity(0.55), lineWidth: 1)
        }
    }
}

struct MenuThroughputBlock: View {
    let title: String
    let downValue: String
    let upValue: String

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(MenuColors.text)
            HStack(spacing: 10) {
                throughputItem(label: "Down", value: downValue, color: MenuColors.blue, icon: "arrow.down")
                throughputItem(label: "Up", value: upValue, color: MenuColors.orange, icon: "arrow.up")
            }
        }
        .padding(10)
        .background(Color(red: 0.88, green: 0.94, blue: 1.0))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(MenuColors.border.opacity(0.65), lineWidth: 1)
        }
    }

    private func throughputItem(label: String, value: String, color: Color, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(MenuColors.muted)
                Text(value)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

struct MenuKeyValueRow: View {
    let label: String
    let value: String
    let valueColor: Color

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(MenuColors.muted)
                .frame(width: 82, alignment: .leading)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(valueColor)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MenuStatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.15))
            .clipShape(Capsule())
    }
}

struct MenuDeviceBandwidthRow: View {
    let client: UniFiClientSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: client.icon)
                    .foregroundStyle(.blue)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(client.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MenuColors.text)
                        .lineLimit(1)
                    Text(client.detail.isEmpty ? "Network client" : client.detail)
                        .font(.caption2)
                        .foregroundStyle(MenuColors.muted)
                        .lineLimit(1)
                }
                Spacer()
                Text(client.liveTrafficText)
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(MenuColors.muted)
            }
        }
        .padding(8)
        .background(MenuColors.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

extension View {
    func menuPanelBackground() -> some View {
        self
            .background(MenuColors.panel)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(MenuColors.border, lineWidth: 1)
            }
    }
}

struct OverviewWidget: Identifiable {
    let id: String
    let section: String
    let title: String
    let value: String
    let detail: String
    let color: Color
    let icon: String
    let kind: OverviewWidgetKind

    var isWide: Bool {
        kind.isWide
    }
}

struct OverviewWidgetSection: Identifiable {
    let id: String
    let title: String
    let widgets: [OverviewWidget]
}

enum OverviewWidgetKind {
    case metric
    case macThroughput
    case routerThroughput
    case routerPingHistory
    case macSpeedTest
    case routerSpeedTest

    var isWide: Bool {
        switch self {
        case .metric:
            return false
        case .macThroughput, .routerThroughput, .routerPingHistory, .macSpeedTest, .routerSpeedTest:
            return true
        }
    }
}

struct LogViewerItem: Identifiable {
    let id = UUID()
    let timestamp: String
    let timeBucket: String
    let source: String
    let kind: String
    let title: String
    let detail: String
    let message: String
    let rawMessage: String
    let color: Color
    let icon: String
}

struct LogViewerGroup: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let count: Int
    let color: Color
    let icon: String
    let items: [LogViewerItem]
}

struct LogTimelineGroupView: View {
    let group: LogViewerGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: group.icon)
                    .foregroundStyle(group.color)
                Text(group.title)
                    .font(.headline)
                Text("\(group.count)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(group.subtitle)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ForEach(group.items.prefix(10)) { item in
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(item.color)
                        .frame(width: 7, height: 7)
                        .padding(.top, 6)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(item.title)
                                .font(.callout.weight(.semibold))
                            Text(item.source)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(item.timestamp)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(item.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding(12)
        .glassSurface()
    }
}

struct LogSummaryGroupView: View {
    let group: LogViewerGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: group.icon)
                    .foregroundStyle(group.color)
                    .frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.title)
                        .font(.headline)
                    Text(group.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(group.count)")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(group.color)
            }

            ForEach(group.items.prefix(5)) { item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.timestamp)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 92, alignment: .leading)
                    Text(item.detail)
                        .font(.caption)
                        .lineLimit(2)
                        .textSelection(.enabled)
                    Spacer()
                }
            }
        }
        .padding(12)
        .glassSurface()
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    let detail: String
    let color: Color
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                Text(title)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
        .glassSurface()
    }
}

struct SectionPanel<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
            content
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SettingsGroupCard<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundStyle(.blue)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()
                .opacity(0.45)

            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }
}

struct SettingsRow<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let control: Content

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.medium))
                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            control
                .frame(width: 360, alignment: .trailing)
        }
        .padding(.vertical, 4)
    }
}

struct PingGauge: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 86)
        .glassSurface()
    }
}

struct ThroughputChart: View {
    let samples: [NetworkSample]
    let maxBytesPerSecond: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Download Mbps", systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label("Upload Mbps", systemImage: "arrow.up")
                    .foregroundStyle(.orange)
                Spacer()
                Text("Last \(samples.count)s")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)

            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    VStack {
                        Divider()
                        Spacer()
                        Divider()
                        Spacer()
                        Divider()
                    }
                    .opacity(0.45)

                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(samples) { sample in
                            HStack(alignment: .bottom, spacing: 1) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(sample.fullLoadActive ? .blue : .cyan)
                                    .frame(height: barHeight(sample.downloadBytesPerSecond, chartHeight: geometry.size.height))
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(.orange)
                                    .frame(height: barHeight(sample.uploadBytesPerSecond, chartHeight: geometry.size.height))
                            }
                            .frame(width: barWidth(totalWidth: geometry.size.width), alignment: .bottom)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 180)

            HStack {
                Text("0 Mbps")
                Spacer()
                Text("Peak \(Self.formatMbps(maxBytesPerSecond))")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(10)
        .glassSurface()
    }

    private func barHeight(_ bytesPerSecond: Double, chartHeight: CGFloat) -> CGFloat {
        guard maxBytesPerSecond > 0 else { return 2 }
        return max(2, CGFloat(bytesPerSecond / maxBytesPerSecond) * chartHeight)
    }

    private func barWidth(totalWidth: CGFloat) -> CGFloat {
        guard !samples.isEmpty else { return 4 }
        return max(4, (totalWidth - CGFloat(samples.count - 1) * 3) / CGFloat(samples.count))
    }

    private static func formatMbps(_ bytesPerSecond: Double) -> String {
        String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }
}

struct RouterInfoCard: View {
    let title: String
    let rows: [(String, String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            ForEach(rows, id: \.0) { label, value in
                HStack(alignment: .firstTextBaseline) {
                    Text(label)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 16)
                    Text(value)
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
                .font(.caption)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }
}

struct UniFiDeviceCard: View {
    let device: UniFiDeviceSummary

    private var statusColor: Color {
        device.statusText.lowercased() == "online" ? .green : .orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: device.icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(statusColor)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(device.name)
                        .font(.headline)
                        .textSelection(.enabled)
                    Text(device.categoryText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Text(device.statusText)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(statusColor)
            }

            VStack(alignment: .leading, spacing: 7) {
                detailRow("Live", device.liveThroughputText)
                detailRow("Total", device.totalTrafficText)
                detailRow("Clients", device.clientText)
                detailRow("Experience", device.experienceText)
                detailRow("Load", device.resourceText)
                detailRow("Model", device.model ?? "n/a")
                detailRow("IP", device.ipAddress ?? "n/a")
                detailRow("Firmware", device.version ?? "n/a")
                detailRow("Uptime", device.uptimeText)
                ForEach(Array(device.radioDetails.prefix(3).enumerated()), id: \.offset) { index, radio in
                    detailRow(index == 0 ? "Radios" : "", radio)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.caption.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

struct NetworkWatchPeerCard: View {
    let peer: NetworkWatchPeer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "desktopcomputer")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.blue)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(peer.name)
                        .font(.headline)
                        .textSelection(.enabled)
                    Text("Last seen \(peer.lastSeen.formatted(date: .omitted, time: .standard))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ForEach(peer.rows, id: \.0) { label, value in
                HStack(alignment: .firstTextBaseline) {
                    Text(label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(value)
                        .font(.caption.monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }
}

struct LatencyAnalysisPanel: View {
    let analysis: LatencyAnalysis

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: analysis.icon)
                    .font(.title2)
                    .foregroundStyle(analysis.color)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Latency Analysis")
                        .font(.headline)
                    Text(analysis.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(analysis.color)
                    Text(analysis.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                Spacer()
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 10, alignment: .top)], spacing: 10) {
                ForEach(analysis.evidenceRows, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(value)
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .padding(8)
                    .background(Color.white.opacity(0.07))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            if !analysis.suspectRows.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Likely contributing clients")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(analysis.suspectRows, id: \.0) { name, detail in
                        HStack {
                            Text(name)
                                .font(.caption.weight(.medium))
                            Spacer()
                            Text(detail)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(14)
        .glassSurface()
    }
}

struct ClientBandwidthSharePanel: View {
    let clients: [UniFiClientSummary]
    let totalDownloadBytesPerSecond: Double
    let totalUploadBytesPerSecond: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Bandwidth by Device", systemImage: "chart.pie.fill")
                    .font(.headline)
                Spacer()
                Text("Upload share points to likely latency culprits")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if clients.isEmpty {
                Text("No live client bandwidth reported by UniFi yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
            } else {
                HStack(alignment: .top, spacing: 14) {
                    bandwidthColumn(
                        title: "Download",
                        total: totalDownloadBytesPerSecond,
                        keyPath: \.liveDownloadBytesPerSecond,
                        color: .blue,
                        icon: "arrow.down"
                    )
                    bandwidthColumn(
                        title: "Upload",
                        total: totalUploadBytesPerSecond,
                        keyPath: \.liveUploadBytesPerSecond,
                        color: .orange,
                        icon: "arrow.up"
                    )
                }
            }
        }
        .padding(14)
        .glassSurface()
    }

    private func bandwidthColumn(
        title: String,
        total: Double,
        keyPath: KeyPath<UniFiClientSummary, Double?>,
        color: Color,
        icon: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                Spacer()
                Text(Self.formatMbps(total))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ForEach(clients) { client in
                let value = client[keyPath: keyPath] ?? 0
                let percent = total > 0 ? value / total : 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: client.icon)
                            .foregroundStyle(.secondary)
                            .frame(width: 14)
                        Text(client.name)
                            .font(.caption)
                            .lineLimit(1)
                        Spacer()
                        Text("\(Self.formatMbps(value)) - \(Int((percent * 100).rounded()))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.secondary.opacity(0.16))
                            Capsule()
                                .fill(color.gradient)
                                .frame(width: max(percent > 0 ? 5 : 0, geometry.size.width * CGFloat(percent)))
                        }
                    }
                    .frame(height: 9)
                    if value == 0, let total = totalBytes(for: client, title: title) {
                        Text("total \(Self.formatData(total))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private static func formatMbps(_ bytesPerSecond: Double) -> String {
        String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }

    private static func formatData(_ bytes: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: "%.1f %@", value, units[index])
    }

    private func totalBytes(for client: UniFiClientSummary, title: String) -> UInt64? {
        title == "Download" ? client.receivedBytes : client.sentBytes
    }
}

struct SpeedTestBars: View {
    let title: String
    let downloadMbps: Double?
    let uploadMbps: Double?
    let subtitle: String

    private var maxValue: Double {
        max(downloadMbps ?? 0, uploadMbps ?? 0, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(title, systemImage: "speedometer")
                    .font(.headline)
                Spacer()
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            VStack(spacing: 10) {
                bar(label: "Download", value: downloadMbps, color: .blue, icon: "arrow.down")
                bar(label: "Upload", value: uploadMbps, color: .orange, icon: "arrow.up")
            }
        }
        .padding(14)
        .glassSurface()
    }

    private func bar(label: String, value: Double?, color: Color, icon: String) -> some View {
        let shown = value ?? 0
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label(label, systemImage: icon)
                    .foregroundStyle(color)
                Spacer()
                Text(value.map { Self.formatMbps($0) } ?? "n/a")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .font(.caption)

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.secondary.opacity(0.16))
                    Capsule()
                        .fill(color.gradient)
                        .frame(width: max(8, geometry.size.width * CGFloat(shown / maxValue)))
                }
            }
            .frame(height: 10)
        }
    }

    private static func formatMbps(_ value: Double) -> String {
        if value >= 100 {
            return "\(Int(value.rounded())) Mbps"
        }
        return String(format: "%.1f Mbps", value)
    }
}

struct RouterThroughputChart: View {
    let samples: [UniFiSample]
    let maxBytesPerSecond: Double

    private var peakDownloadBytesPerSecond: Double {
        samples.map(\.downloadBytesPerSecond).max() ?? 0
    }

    private var peakUploadBytesPerSecond: Double {
        samples.map(\.uploadBytesPerSecond).max() ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Router Throughput", systemImage: "waveform.path")
                    .font(.headline)
                Spacer()
                Text("Last \(samples.count * Int(unifiAutoRefreshInterval))s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    VStack {
                        Divider()
                        Spacer()
                        Divider()
                        Spacer()
                        Divider()
                    }
                    .opacity(0.4)

                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(samples) { sample in
                            HStack(alignment: .bottom, spacing: 1) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(.blue.gradient)
                                    .frame(height: barHeight(sample.downloadBytesPerSecond, chartHeight: geometry.size.height))
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(.orange.gradient)
                                    .frame(height: barHeight(sample.uploadBytesPerSecond, chartHeight: geometry.size.height))
                            }
                            .frame(width: barWidth(totalWidth: geometry.size.width), alignment: .bottom)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 180)

            HStack {
                Label("Down", systemImage: "arrow.down")
                    .foregroundStyle(.blue)
                Label("Up", systemImage: "arrow.up")
                    .foregroundStyle(.orange)
                Spacer()
                Text("Peak down \(Self.formatMbps(peakDownloadBytesPerSecond))")
                Text("Peak up \(Self.formatMbps(peakUploadBytesPerSecond))")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .glassSurface()
    }

    private func barHeight(_ bytesPerSecond: Double, chartHeight: CGFloat) -> CGFloat {
        guard maxBytesPerSecond > 0 else { return 2 }
        return max(2, CGFloat(bytesPerSecond / maxBytesPerSecond) * chartHeight)
    }

    private func barWidth(totalWidth: CGFloat) -> CGFloat {
        guard !samples.isEmpty else { return 4 }
        return max(4, (totalWidth - CGFloat(samples.count - 1) * 3) / CGFloat(samples.count))
    }

    private static func formatMbps(_ bytesPerSecond: Double) -> String {
        String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }
}

struct RouterPingHistoryChart: View {
    let samples: [UniFiSample]

    private var values: [Double] {
        samples.compactMap(\.latencyMilliseconds)
    }

    private var maxLatency: Double {
        max(values.max() ?? 1, 1)
    }

    private var currentLatency: Double? {
        samples.last?.latencyMilliseconds
    }

    private var averageLatency: Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    private var missingCount: Int {
        samples.filter { $0.latencyMilliseconds == nil }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Router Ping History", systemImage: "timer")
                    .font(.headline)
                Spacer()
                Text("Last \(samples.count * Int(unifiAutoRefreshInterval))s")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    VStack {
                        Divider()
                        Spacer()
                        Divider()
                        Spacer()
                        Divider()
                    }
                    .opacity(0.4)

                    HStack(alignment: .bottom, spacing: 3) {
                        ForEach(samples) { sample in
                            RoundedRectangle(cornerRadius: 2)
                                .fill((sample.latencyMilliseconds ?? 0) > 100 ? Color.orange : Color.green)
                                .frame(height: barHeight(sample.latencyMilliseconds ?? 0, chartHeight: geometry.size.height))
                                .frame(width: barWidth(totalWidth: geometry.size.width), alignment: .bottom)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 140)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8, alignment: .top)], spacing: 8) {
                RouterPingNumber(title: "Now", value: currentLatency.map(formatMilliseconds) ?? "n/a", color: .green)
                RouterPingNumber(title: "Avg", value: averageLatency.map(formatMilliseconds) ?? "n/a", color: .teal)
                RouterPingNumber(title: "Low", value: values.min().map(formatMilliseconds) ?? "n/a", color: .mint)
                RouterPingNumber(title: "High", value: values.max().map(formatMilliseconds) ?? "n/a", color: .orange)
                RouterPingNumber(title: "Missing", value: "\(missingCount)", color: missingCount == 0 ? .secondary : .red)
            }
        }
        .padding(14)
        .glassSurface()
    }

    private func barHeight(_ latency: Double, chartHeight: CGFloat) -> CGFloat {
        guard maxLatency > 0 else { return 2 }
        return max(2, CGFloat(latency / maxLatency) * chartHeight)
    }

    private func barWidth(totalWidth: CGFloat) -> CGFloat {
        guard !samples.isEmpty else { return 4 }
        return max(4, (totalWidth - CGFloat(samples.count - 1) * 3) / CGFloat(samples.count))
    }

    private func formatMilliseconds(_ value: Double) -> String {
        value < 100 ? String(format: "%.1f ms", value) : "\(Int(value.rounded())) ms"
    }
}

struct RouterPingNumber: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 42)
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct ActionWidget: View {
    let title: String
    let value: String
    let detail: String
    let icon: String
    let color: Color
    let buttonTitle: String
    let buttonIcon: String
    let isRunning: Bool
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer()

            if isRunning {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                action()
            } label: {
                Label(buttonTitle, systemImage: buttonIcon)
            }
            .buttonStyle(.borderedProminent)
            .disabled(disabled)
        }
        .padding(14)
        .glassSurface()
    }
}

struct RouterDiagnosticsPanel: View {
    @Binding var target: String
    let isRunning: Bool
    let output: String
    let errorText: String?
    let runPing: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Label("Router Ping", systemImage: "terminal")
                    .font(.headline)
                TextField("Host or IP", text: $target)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 240)
                Button {
                    runPing()
                } label: {
                    Label("Ping", systemImage: "dot.radiowaves.left.and.right")
                }
                .disabled(isRunning)
                Spacer()
            }

            if isRunning {
                ProgressView()
                    .progressViewStyle(.linear)
            }
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            if !output.isEmpty {
                Text(output)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .glassSurface()
            }
        }
        .padding(14)
        .glassSurface()
    }
}

struct RouterClientTestPanel: View {
    let isRunning: Bool
    let result: String
    let detail: String
    let run: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "arrow.left.arrow.right.circle")
                .font(.title2)
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 3) {
                Text("Router to This Mac")
                    .font(.headline)
                Text(result)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer()
            if isRunning {
                ProgressView()
                    .controlSize(.small)
            }
            Button {
                run()
            } label: {
                Label("Test Link", systemImage: "play.circle")
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRunning)
        }
        .padding(14)
        .glassSurface()
    }
}

extension View {
    func glassSurface() -> some View {
        self
            .background(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.16),
                        Color.white.opacity(0.07)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.28), radius: 20, x: 0, y: 10)
    }
}

struct PingServerRow: View {
    let target: PingTargetStatus
    let isPrimary: Bool
    let setPrimary: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: target.online == false ? "xmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(target.color)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(target.name)
                        .font(.callout.weight(.semibold))
                    if isPrimary {
                        Text("Primary")
                            .font(.caption)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.blue)
                            .clipShape(Capsule())
                    }
                }
                Text(target.displayAddress)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(target.rttText)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(target.color)
                Text(target.lossText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 90, alignment: .trailing)

            Button {
                setPrimary()
            } label: {
                Image(systemName: "scope")
            }
            .help("Use as primary outage target")
            .buttonStyle(.bordered)
            .disabled(isPrimary)

            Button {
                remove()
            } label: {
                Image(systemName: "trash")
            }
            .help("Remove ping server")
            .buttonStyle(.bordered)
            .disabled(isPrimary)
        }
        .padding(10)
        .glassSurface()
    }
}

struct TargetRow: View {
    let title: String
    let primary: String
    let secondary: String
    let icon: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(primary)
                    .font(.callout.monospaced())
                    .lineLimit(2)
                    .textSelection(.enabled)
                Text(secondary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .textSelection(.enabled)
            }
            Spacer()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface()
    }
}

struct SavedUniFiCredentials: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var consoleURL: String
    var site: String
    var username: String
    var password: String = ""
    var apiKey: String = ""
}

final class UniFiCredentialStore {
    private let defaults = UserDefaults.standard
    private let service = "NetworkWatch.UniFi"
    private let profilesKey = "unifi.profiles"
    private let defaultProfileIDKey = "unifi.defaultProfileID"
    private let autoConnectKey = "unifi.autoConnect"

    func load() -> SavedUniFiCredentials? {
        loadDefaultProfile()
    }

    var autoConnectEnabled: Bool {
        get { defaults.object(forKey: autoConnectKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: autoConnectKey) }
    }

    var defaultProfileID: String {
        get { defaults.string(forKey: defaultProfileIDKey) ?? "" }
        set { defaults.set(newValue, forKey: defaultProfileIDKey) }
    }

    func loadProfiles() -> [SavedUniFiCredentials] {
        guard let data = defaults.data(forKey: profilesKey),
              let profiles = try? JSONDecoder().decode([SavedUniFiCredentials].self, from: data) else {
            return []
        }
        return profiles.map { profile in
            var hydrated = profile
            hydrated.password = readSecret(account: "password:\(profile.id)") ?? ""
            hydrated.apiKey = readSecret(account: "apiKey:\(profile.id)") ?? ""
            return hydrated
        }
    }

    func loadDefaultProfile() -> SavedUniFiCredentials? {
        let profiles = loadProfiles()
        if let profile = profiles.first(where: { $0.id == defaultProfileID }) {
            return profile
        }
        return profiles.first
    }

    @discardableResult
    func save(consoleURL: String, site: String, username: String, password: String, apiKey: String) -> SavedUniFiCredentials {
        let trimmedURL = consoleURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = profileID(for: trimmedURL)
        let name = URL(string: trimmedURL)?.host() ?? trimmedURL
        var profiles = loadProfiles().filter { $0.id != id }
        let profile = SavedUniFiCredentials(
            id: id,
            name: name.isEmpty ? "UniFi Console" : name,
            consoleURL: trimmedURL,
            site: site.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            apiKey: apiKey
        )
        profiles.insert(profile, at: 0)
        saveProfiles(profiles.map { profile in
            var redacted = profile
            redacted.password = ""
            redacted.apiKey = ""
            return redacted
        })
        saveSecret(password, account: "password:\(id)")
        saveSecret(apiKey, account: "apiKey:\(id)")
        defaultProfileID = id
        return profile
    }

    func clear() {
        for profile in loadProfiles() {
            deleteSecret(account: "password:\(profile.id)")
            deleteSecret(account: "apiKey:\(profile.id)")
        }
        defaults.removeObject(forKey: profilesKey)
        defaults.removeObject(forKey: defaultProfileIDKey)
        defaults.set(false, forKey: autoConnectKey)
    }

    private func saveProfiles(_ profiles: [SavedUniFiCredentials]) {
        guard let data = try? JSONEncoder().encode(profiles) else { return }
        defaults.set(data, forKey: profilesKey)
    }

    private func profileID(for consoleURL: String) -> String {
        let normalized = consoleURL.lowercased()
        return String(normalized.unicodeScalars.map(\.value).reduce(UInt32(5381)) { (($0 << 5) &+ $0) &+ $1 })
    }

    private func readSecret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func saveSecret(_ value: String, account: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: data
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData as String] = data
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    private func deleteSecret(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

@MainActor
final class NetworkMonitor: ObservableObject {
    @Published var samples: [NetworkSample] = []
    @Published var unifiSamples: [UniFiSample] = []
    @Published var events: [NetworkEvent] = []
    @Published var pingTargets: [PingTargetStatus] = [
        PingTargetStatus(name: "Cloudflare DNS", host: "1.1.1.1"),
        PingTargetStatus(name: "Google DNS", host: "8.8.8.8"),
        PingTargetStatus(name: "Quad9 DNS", host: "9.9.9.9")
    ]
    @Published var isOnline = true
    @Published var lastPingMilliseconds: Double?
    @Published var pingHost = defaultPingHost
    @Published var selectedPingPresetValue = pingServerPresets[0].value
    @Published var customPingTargetInput = ""
    @Published var selectedSpeedPresetValue = speedServerPresets[0].value
    @Published var customSpeedTestURLInput = ""
    @Published var speedTestURLString = fullSpeedTestURL.absoluteString
    @Published var selectedUploadPresetValue = uploadServerPresets[0].value
    @Published var customUploadTestURLInput = ""
    @Published var uploadTestURLString = defaultUploadTestURL.absoluteString
    @Published var alertOnOutage = true
    @Published var alertOnHighPing = true
    @Published var alertSoundsEnabled = true
    @Published var alertOnRouterInternetLoss = true
    @Published var alertOnRouterHighPing = true
    @Published var alertOnRouterZeroThroughput = true
    @Published var highPingThreshold: Double = 250
    @Published var routerHighPingThreshold: Double = 250
    @Published var routerZeroThroughputSeconds: Double = 5
    @Published var discordWebhookURLString = ""
    @Published var discordWebhookStatusText = "Discord webhook not tested"
    @Published var discordOnMacOutage = false
    @Published var discordOnMacRestored = true
    @Published var discordOnMacHighPing = false
    @Published var discordOnRouterInternetLoss = false
    @Published var discordOnRouterHighPing = true
    @Published var discordOnRouterZeroThroughput = false
    @Published var webServerEnabled = false
    @Published var webServerPort = 48763
    @Published var networkWatchSharingEnabled = false
    @Published var networkWatchPeerDiscoveryEnabled = true
    @Published var networkWatchPeers: [NetworkWatchPeer] = []
    @Published var webServerStatusText = "Web dashboard disabled"
    @Published var outageCount = 0
    @Published var fullSpeedModeEnabled = false
    @Published var speedTestInProgress = false
    @Published var speedTestProgress = 0.0
    @Published var lastSpeedTest: SpeedTestResult?
    @Published var speedTestErrorText: String?
    @Published var currentBenchmarkDirection: TransferDirection?
    @Published var benchmarkStreamCount = defaultBenchmarkStreams
    @Published var lastPingUpdatedAt: Date?
    @Published var pingResolvedAddresses: [String] = []
    @Published var speedTestResolvedAddresses: [String] = []
    @Published var tracerouteTarget = defaultPingHost
    @Published var tracerouteInProgress = false
    @Published var tracerouteOutput = ""
    @Published var tracerouteErrorText: String?
    @Published var lastTracerouteFinishedAt: Date?
    @Published var fullLoadDownloadedBytes: UInt64 = 0
    @Published var fullLoadStartedAt: Date?
    @Published var fullLoadStoppedAt: Date?
    @Published var fullUploadModeEnabled = false
    @Published var fullUploadTransferredBytes: UInt64 = 0
    @Published var fullUploadStartedAt: Date?
    @Published var fullUploadStoppedAt: Date?
    @Published var unifiConsoleURLInput = "https://192.168.1.1"
    @Published var unifiSiteInput = "default"
    @Published var unifiUsernameInput = ""
    @Published var unifiPasswordInput = ""
    @Published var unifiAPIKeyInput = ""
    @Published var saveUniFiCredentials = true
    @Published var showUniFiPassword = false
    @Published var showAdvancedUniFiFields = false
    @Published var autoConnectUniFi = true
    @Published var savedUniFiProfiles: [SavedUniFiCredentials] = []
    @Published var selectedUniFiProfileID = ""
    @Published var overviewWidgetIDs: Set<String> = Set(["internet", "ping", "macDown", "macUp", "macThroughput", "macSpeedTest", "router", "routerDown", "routerUp", "routerThroughput", "routerPingHistory", "routerSpeedTest"])
    @Published var overviewWidgetOrder: [String] = [
        "internet", "ping", "macDown", "macUp", "macPeak", "macThroughput", "macSpeedTest",
        "router", "routerWan", "routerDown", "routerUp", "routerPing", "routerPingHistory", "routerThroughput", "routerClients", "routerSpeed", "routerSpeedTest"
    ]
    @Published var unifiConnecting = false
    @Published var unifiConnected = false
    @Published var unifiErrorText: String?
    @Published var unifiSnapshot = UniFiSnapshot.empty
    @Published var unifiSpeedTestInProgress = false
    @Published var recentUniFiSpeedTests: [UniFiSpeedTest] = []
    @Published var unifiDiagnosticTarget = "1.1.1.1"
    @Published var unifiDiagnosticInProgress = false
    @Published var unifiDiagnosticOutput = ""
    @Published var unifiDiagnosticErrorText: String?
    @Published var routerClientTestInProgress = false
    @Published var routerClientTestResultText = "Not run"
    @Published var routerClientTestDetailText = "Tests Mac-to-router latency and download path where router endpoints are available."
    @Published var localRouterPingMilliseconds: Double?
    @Published var selectedLogName = "Everything"
    @Published var logViewerMode: LogViewerMode = .timeline
    @Published var logViewerText = ""
    @Published var logViewerErrorText: String?
    @Published var logViewerLoadedAt: Date?
    @Published var recentEventsFilter: RecentEventsFilter = .all
    @Published var macInterfaceInfo = MacInterfaceInfo.unknown
    @Published var internetVerificationText = "Primary target"

    let logFolder: URL

    private let logger: NetworkLogger
    private let fullDownloadLoad = ContinuousDownloadLoad()
    private let fullUploadLoad = ContinuousDownloadLoad()
    private let lowMonitorDownloadLoad = ContinuousDownloadLoad()
    private let lowMonitorUploadLoad = ContinuousDownloadLoad()
    private var timer: Timer?
    private var unifiFastTimer: Timer?
    private var previousCounters: InterfaceCounters?
    private var fullLoadStartReceivedBytes: UInt64?
    private var fullUploadStartSentBytes: UInt64?
    private var outageStartedAt: Date?
    private var pendingOutageStartedAt: Date?
    private var pendingOutageError = "Ping timeout"
    private var highPingAlertArmed = true
    private var routerInternetAlertArmed = true
    private var routerHighPingAlertArmed = true
    private var routerZeroThroughputAlertArmed = true
    private var routerZeroThroughputStartedAt: Date?
    private var lastMacInterfaceRefreshAt: Date?
    private var lastStatusLine = "Starting monitor..."
    private var speedTestProgressTimer: Timer?
    private var speedTestStartedAt: Date?
    private var lastSpeedTestRunAt: Date?
    private var unifiClient: UniFiClient?
    private var lastUniFiRefreshAt: Date?
    private var lastUniFiFastRefreshAt: Date?
    private var shouldReconnectUniFi = false
    private var nextUniFiReconnectAt: Date?
    private var unifiReconnectAttempt = 0
    private var unifiRefreshInProgress = false
    private var unifiFastRefreshInProgress = false
    private var previousUniFiClientCounters: [String: (receivedBytes: UInt64, sentBytes: UInt64, date: Date)] = [:]
    private var webServer: LocalStatusWebServer?
    private var peerBrowser: NetworkWatchPeerBrowser?
    private let credentialStore = UniFiCredentialStore()

    init() {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
        logFolder = base.appendingPathComponent("Logs/NetworkWatch", isDirectory: true)
        logger = NetworkLogger(folder: logFolder)
        loadAlertSettings()
        loadWebServerSettings()
        loadSavedUniFiCredentials()
        autoConnectUniFi = credentialStore.autoConnectEnabled
        if let savedWidgets = UserDefaults.standard.array(forKey: "overview.widgetIDs") as? [String], !savedWidgets.isEmpty {
            overviewWidgetIDs = Set(savedWidgets)
        }
        if let savedOrder = UserDefaults.standard.array(forKey: "overview.widgetOrder") as? [String], !savedOrder.isEmpty {
            overviewWidgetOrder = savedOrder
        }
        NotificationManager.shared.requestPermission()
    }

    var menuBarIcon: String {
        isOnline ? "network" : "wifi.exclamationmark"
    }

    var statusLine: String {
        lastStatusLine
    }

    var appVersionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? fallbackAppVersion
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? version : "\(version) (\(build))"
    }

    var logFileOptions: [String] {
        [
            "Everything",
            "Router Samples",
            "Router Speed Tests",
            "Router Clients",
            "Router Diagnostics",
            "Router Client Tests",
            "Speed Tests",
            "Ping Targets",
            "Traceroutes",
            "Outages",
            "Errors",
            "Events"
        ]
    }

    var logViewerStatusText: String {
        guard let logViewerLoadedAt else { return "Not loaded" }
        return "Loaded \(logViewerLoadedAt.formatted(date: .omitted, time: .standard))"
    }

    var logViewerItems: [LogViewerItem] {
        logViewerText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .suffix(250)
            .map { parseLogLine(String($0)) }
    }

    var logViewerTimelineGroups: [LogViewerGroup] {
        let items = logViewerItems
        let keys = orderedUnique(items.map { "\($0.timeBucket)|\($0.source)|\($0.kind)" })
        return keys.compactMap { key in
            let pieces = key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard pieces.count == 3 else { return nil }
            let groupItems = items.filter { $0.timeBucket == pieces[0] && $0.source == pieces[1] && $0.kind == pieces[2] }
            guard let first = groupItems.first else { return nil }
            return LogViewerGroup(
                id: key,
                title: "\(first.source) \(first.kind)",
                subtitle: first.timeBucket,
                count: groupItems.count,
                color: first.color,
                icon: first.icon,
                items: groupItems
            )
        }
    }

    var logViewerSummaryGroups: [LogViewerGroup] {
        let items = logViewerItems
        let keys = orderedUnique(items.map { "\($0.source)|\($0.kind)|\($0.title)" })
        return keys.compactMap { key in
            let pieces = key.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard pieces.count == 3 else { return nil }
            let groupItems = items.filter { $0.source == pieces[0] && $0.kind == pieces[1] && $0.title == pieces[2] }
            guard let first = groupItems.first else { return nil }
            return LogViewerGroup(
                id: key,
                title: first.title,
                subtitle: "\(first.source) - \(first.kind)",
                count: groupItems.count,
                color: first.color,
                icon: first.icon,
                items: groupItems
            )
        }
    }

    var filteredEvents: [NetworkEvent] {
        events.filter { event in
            switch recentEventsFilter {
            case .all:
                true
            case .mac:
                event.source == .mac
            case .unifi:
                event.source == .unifi
            }
        }
    }

    var allOverviewWidgets: [OverviewWidget] {
        [
            OverviewWidget(id: "internet", section: "Mac", title: "Internet", value: isOnline ? "Online" : "Offline", detail: currentOutageText, color: isOnline ? .green : .red, icon: isOnline ? "checkmark.seal.fill" : "exclamationmark.triangle.fill", kind: .metric),
            OverviewWidget(id: "ping", section: "Mac", title: "Mac Ping", value: lastPingText, detail: lastPingDetailText, color: pingColor, icon: "dot.radiowaves.left.and.right", kind: .metric),
            OverviewWidget(id: "macDown", section: "Mac", title: "Mac Down", value: downloadText, detail: downloadDetailText, color: .blue, icon: "arrow.down.circle.fill", kind: .metric),
            OverviewWidget(id: "macUp", section: "Mac", title: "Mac Up", value: uploadText, detail: "Current upload throughput", color: .orange, icon: "arrow.up.circle.fill", kind: .metric),
            OverviewWidget(id: "macPeak", section: "Mac", title: "Mac Peak", value: peakDownloadText, detail: "60s peak download", color: .indigo, icon: "chart.line.uptrend.xyaxis", kind: .metric),
            OverviewWidget(id: "macThroughput", section: "Mac", title: "Mac Throughput", value: chartScaleText, detail: "Live Mac throughput chart", color: .blue, icon: "waveform.path", kind: .macThroughput),
            OverviewWidget(id: "macSpeedTest", section: "Mac", title: "Mac Speed Test", value: fullSpeedDownloadText, detail: localSpeedTestVisualizationText, color: .blue, icon: "desktopcomputer.and.arrow.down", kind: .macSpeedTest),
            OverviewWidget(id: "router", section: "Router", title: "UniFi", value: unifiConnectionText, detail: unifiStatusText, color: unifiConnected ? .green : .secondary, icon: unifiConnected ? "checkmark.circle.fill" : "network", kind: .metric),
            OverviewWidget(id: "routerWan", section: "Router", title: "WAN", value: unifiWanText, detail: unifiWanDetailText, color: unifiConnected ? .blue : .secondary, icon: "globe", kind: .metric),
            OverviewWidget(id: "routerDown", section: "Router", title: "Router Down", value: unifiLiveDownloadText, detail: "WAN receive rate", color: unifiConnected ? .blue : .secondary, icon: "arrow.down.forward.circle", kind: .metric),
            OverviewWidget(id: "routerUp", section: "Router", title: "Router Up", value: unifiLiveUploadText, detail: "WAN transmit rate", color: unifiConnected ? .orange : .secondary, icon: "arrow.up.forward.circle", kind: .metric),
            OverviewWidget(id: "routerPing", section: "Router", title: "Router Ping", value: unifiLatencyText, detail: unifiUptimeText, color: unifiConnected ? .green : .secondary, icon: "timer", kind: .metric),
            OverviewWidget(id: "routerPingHistory", section: "Router", title: "Router Ping History", value: unifiLatencyText, detail: "Router latency over time", color: unifiConnected ? .green : .secondary, icon: "chart.xyaxis.line", kind: .routerPingHistory),
            OverviewWidget(id: "routerThroughput", section: "Router", title: "Router Throughput", value: unifiLiveDownloadText, detail: "WAN upload/download chart", color: unifiConnected ? .blue : .secondary, icon: "waveform.path", kind: .routerThroughput),
            OverviewWidget(id: "routerClients", section: "Router", title: "Clients", value: unifiClientsText, detail: unifiDevicesText, color: unifiConnected ? .teal : .secondary, icon: "desktopcomputer", kind: .metric),
            OverviewWidget(id: "routerSpeed", section: "Router", title: "Router Test", value: unifiSpeedTestText, detail: unifiSpeedTestDetailText, color: unifiConnected ? .purple : .secondary, icon: "speedometer", kind: .metric),
            OverviewWidget(id: "routerSpeedTest", section: "Router", title: "Router Speed Test", value: unifiSpeedTestText, detail: unifiSpeedTestDetailText, color: unifiConnected ? .purple : .secondary, icon: "router", kind: .routerSpeedTest)
        ]
    }

    var overviewWidgets: [OverviewWidget] {
        orderedOverviewWidgets.filter { overviewWidgetIDs.contains($0.id) }
    }

    var orderedOverviewWidgets: [OverviewWidget] {
        let widgetsByID = Dictionary(uniqueKeysWithValues: allOverviewWidgets.map { ($0.id, $0) })
        let ordered = overviewWidgetOrder.compactMap { widgetsByID[$0] }
        let missing = allOverviewWidgets.filter { !overviewWidgetOrder.contains($0.id) }
        return ordered + missing
    }

    var overviewWidgetSections: [OverviewWidgetSection] {
        let widgets = overviewWidgets
        let sections = orderedUnique(widgets.map(\.section))
        return sections.map { section in
            OverviewWidgetSection(
                id: section,
                title: section,
                widgets: widgets.filter { $0.section == section }
            )
        }
    }

    func setOverviewWidget(_ id: String, enabled: Bool) {
        if enabled {
            overviewWidgetIDs.insert(id)
        } else {
            overviewWidgetIDs.remove(id)
        }
        UserDefaults.standard.set(Array(overviewWidgetIDs), forKey: "overview.widgetIDs")
    }

    func moveOverviewWidget(_ id: String, offset: Int) {
        var order = overviewWidgetOrder
        for widget in allOverviewWidgets where !order.contains(widget.id) {
            order.append(widget.id)
        }
        guard let index = order.firstIndex(of: id) else { return }
        let newIndex = max(0, min(order.count - 1, index + offset))
        guard index != newIndex else { return }
        let item = order.remove(at: index)
        order.insert(item, at: newIndex)
        overviewWidgetOrder = order
        UserDefaults.standard.set(order, forKey: "overview.widgetOrder")
    }

    private func orderedUnique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var output: [String] = []
        for value in values where !seen.contains(value) {
            seen.insert(value)
            output.append(value)
        }
        return output
    }

    var lastPingText: String {
        guard let lastPingMilliseconds else { return "Timeout" }
        return formatMilliseconds(lastPingMilliseconds)
    }

    var averagePingText: String {
        let values = recentPingValues(limit: 10)
        guard !values.isEmpty else { return "n/a" }
        let average = values.reduce(0, +) / Double(values.count)
        return formatMilliseconds(average)
    }

    var jitterText: String {
        let values = recentPingValues(limit: 10)
        guard values.count > 1 else { return "n/a" }
        let diffs = zip(values.dropFirst(), values).map { abs($0 - $1) }
        let jitter = diffs.reduce(0, +) / Double(diffs.count)
        return formatMilliseconds(jitter)
    }

    var minPingText: String {
        guard let minPing = recentPingValues(limit: 60).min() else { return "n/a" }
        return formatMilliseconds(minPing)
    }

    var maxPingText: String {
        guard let maxPing = recentPingValues(limit: 60).max() else { return "n/a" }
        return formatMilliseconds(maxPing)
    }

    var packetLossText: String {
        let recent = Array(samples.suffix(60))
        guard !recent.isEmpty else { return "n/a" }
        let lost = recent.filter { !$0.online }.count
        let percent = Double(lost) / Double(recent.count) * 100
        return String(format: "%.0f%%", percent)
    }

    var packetLossColor: Color {
        let recent = Array(samples.suffix(60))
        guard !recent.isEmpty else { return .secondary }
        let lost = recent.filter { !$0.online }.count
        if lost == 0 { return .green }
        if lost < 3 { return .orange }
        return .red
    }

    var lastPingAgeText: String {
        guard let lastPingUpdatedAt else { return "No ping yet" }
        let age = Date().timeIntervalSince(lastPingUpdatedAt)
        if age < 1.5 {
            return "Updated just now"
        }
        return "Updated \(Int(age.rounded()))s ago"
    }

    var lastPingDetailText: String {
        if internetVerificationText == "Primary target" {
            return "RTT to \(pingTargetDisplayText) - \(lastPingAgeText)"
        }
        return "\(internetVerificationText) - \(lastPingAgeText)"
    }

    var pingTargetDisplayText: String {
        if pingResolvedAddresses.isEmpty || pingResolvedAddresses.contains(pingHost) {
            return pingHost
        }
        return "\(pingHost) -> \(pingResolvedAddresses.prefix(3).joined(separator: ", "))"
    }

    var pingResolvedDisplayText: String {
        if pingResolvedAddresses.isEmpty {
            return "Resolving IP address..."
        }
        return "Resolved IP: \(pingResolvedAddresses.prefix(6).joined(separator: ", "))"
    }

    var speedTestHostDisplayText: String {
        speedTestURL.host() ?? speedTestURL.absoluteString
    }

    var speedTestURLDisplayText: String {
        speedTestURL.absoluteString
    }

    var speedTestResolvedDisplayText: String {
        if speedTestResolvedAddresses.isEmpty {
            return "Resolving IP address for \(speedTestHostDisplayText)..."
        }
        return "\(speedTestHostDisplayText) -> \(speedTestResolvedAddresses.prefix(6).joined(separator: ", "))"
    }

    var speedTestURL: URL {
        URL(string: speedTestURLString.trimmingCharacters(in: .whitespacesAndNewlines)) ?? fullSpeedTestURL
    }

    var uploadTestURL: URL {
        URL(string: uploadTestURLString.trimmingCharacters(in: .whitespacesAndNewlines)) ?? defaultUploadTestURL
    }

    var uploadTestURLDisplayText: String {
        uploadTestURL.absoluteString
    }

    var tracerouteStatusText: String {
        if tracerouteInProgress {
            return "Tracing route to \(cleanTracerouteTarget())"
        }
        if let lastTracerouteFinishedAt {
            return "Last run \(lastTracerouteFinishedAt.formatted(date: .omitted, time: .standard))"
        }
        return "No traceroute run yet"
    }

    var tracerouteOutputText: String {
        if tracerouteOutput.isEmpty {
            return "Traceroute output will appear here."
        }
        return tracerouteOutput
    }

    var downloadText: String {
        formatMbps(samples.last?.downloadBytesPerSecond ?? 0)
    }

    var macConnectionSummaryText: String {
        isOnline ? macInterfaceInfo.summary : "Offline"
    }

    var macConnectionDetailText: String {
        isOnline ? macInterfaceInfo.detail : currentOutageText
    }

    var macConnectionTypeText: String {
        macInterfaceInfo.typeText
    }

    var macLinkSpeedText: String {
        macInterfaceInfo.linkSpeedText
    }

    var macConnectionPrimaryRows: [(String, String)] {
        [
            ("Status", macInternetStatusText),
            ("Type", macInterfaceInfo.connectionType),
            ("Service", macInterfaceInfo.serviceName ?? "n/a"),
            ("Interface", macInterfaceInfo.interfaceName ?? "n/a"),
            ("Link Speed", macInterfaceInfo.linkSpeedText),
            ("Detected", macInterfaceInfo.updatedAt.formatted(date: .omitted, time: .standard))
        ]
    }

    var macConnectionWiFiRows: [(String, String)] {
        [
            ("SSID", macInterfaceInfo.ssid ?? "n/a"),
            ("Band", macInterfaceInfo.bandText ?? "n/a"),
            ("Channel", macInterfaceInfo.channelText ?? "n/a"),
            ("Auth", macInterfaceInfo.authType ?? "n/a"),
            ("PHY Mode", macInterfaceInfo.phyMode ?? "n/a"),
            ("BSSID", macInterfaceInfo.bssid ?? "n/a"),
            ("RSSI", macInterfaceInfo.rssi.map { "\($0) dBm" } ?? "n/a"),
            ("Noise", macInterfaceInfo.noise.map { "\($0) dBm" } ?? "n/a")
        ]
    }

    var macConnectionNetworkRows: [(String, String)] {
        [
            ("IPv4", macInterfaceInfo.ipv4Address ?? "n/a"),
            ("Router", macInterfaceInfo.routerAddress ?? "n/a"),
            ("Subnet", macInterfaceInfo.subnetMask ?? "n/a"),
            ("MAC", macInterfaceInfo.macAddress ?? "n/a")
        ]
    }

    var uploadText: String {
        formatMbps(samples.last?.uploadBytesPerSecond ?? 0)
    }

    var maxRecentSpeed: Double {
        let values = samples.suffix(90).flatMap { [$0.downloadBytesPerSecond, $0.uploadBytesPerSecond] }
        return max(values.max() ?? 1, 1)
    }

    var maxRecentUniFiSpeed: Double {
        let values = unifiSamples.suffix(180).flatMap { [$0.downloadBytesPerSecond, $0.uploadBytesPerSecond] }
        return max(values.max() ?? 1, 1)
    }

    var downloadDetailText: String {
        fullSpeedModeEnabled ? "Active full-load download" : "Passive interface throughput"
    }

    var averageDownloadText: String {
        let recent = samples.suffix(60).map(\.downloadBytesPerSecond)
        guard !recent.isEmpty else { return "0.0 Mbps" }
        return formatMbps(recent.reduce(0, +) / Double(recent.count))
    }

    var peakDownloadText: String {
        let peak = samples.suffix(60).map(\.downloadBytesPerSecond).max() ?? 0
        return formatMbps(peak)
    }

    var chartScaleText: String {
        formatMbps(maxRecentSpeed)
    }

    var fullSpeedDownloadText: String {
        guard let lastSpeedTest else {
            return speedTestInProgress ? "Testing..." : "Not run"
        }
        return formatMbps(lastSpeedTest.bytesPerSecond)
    }

    var localSpeedTestDownloadMbps: Double? {
        guard lastSpeedTest?.direction == .download else { return nil }
        return (lastSpeedTest?.bytesPerSecond ?? 0) * 8 / 1_000_000
    }

    var localSpeedTestUploadMbps: Double? {
        guard lastSpeedTest?.direction == .upload else { return nil }
        return (lastSpeedTest?.bytesPerSecond ?? 0) * 8 / 1_000_000
    }

    var localSpeedTestVisualizationText: String {
        if speedTestInProgress {
            return speedTestScheduleText
        }
        guard let lastSpeedTest else { return "No Mac benchmark yet" }
        return "\(lastSpeedTest.direction.label) - \(lastSpeedTestDurationText) - \(lastSpeedTestDataText)"
    }

    var lastBenchmarkDirectionText: String {
        if let currentBenchmarkDirection {
            return currentBenchmarkDirection.runningLabel
        }
        return lastSpeedTest?.direction.label ?? "n/a"
    }

    var fullSpeedModeText: String {
        fullSpeedModeEnabled ? "Full download active" : "Low monitor"
    }

    var lastSpeedTestDataText: String {
        guard let lastSpeedTest else { return "n/a" }
        return formatData(lastSpeedTest.bytesTransferred)
    }

    var lastSpeedTestDurationText: String {
        guard let lastSpeedTest else { return "n/a" }
        return String(format: "%.1fs", lastSpeedTest.duration)
    }

    var benchmarkStreamsText: String {
        "\(benchmarkStreamCount)"
    }

    var speedTestScheduleText: String {
        if speedTestInProgress {
            return "Running \(benchmarkStreamCount) streams"
        }
        return "Manual 10-second benchmark"
    }

    var fullLoadDataText: String {
        formatData(fullLoadDownloadedBytes)
    }

    var fullUploadDataText: String {
        formatData(fullUploadTransferredBytes)
    }

    var fullLoadRuntimeText: String {
        if let fullLoadStartedAt {
            return formatDuration(Date().timeIntervalSince(fullLoadStartedAt))
        }
        if let fullLoadStoppedAt {
            return "Stopped \(fullLoadStoppedAt.formatted(date: .omitted, time: .standard))"
        }
        return "Off"
    }

    var pingColor: Color {
        guard let lastPingMilliseconds else { return .red }
        if lastPingMilliseconds >= highPingThreshold { return .orange }
        if lastPingMilliseconds >= 100 { return .yellow }
        return .green
    }

    var currentOutageText: String {
        guard let outageStartedAt else { return "No active outage" }
        return "Since \(outageStartedAt.formatted(date: .omitted, time: .standard))"
    }

    var macInternetStatusText: String {
        if !isOnline {
            return "Offline"
        }
        if let pendingOutageStartedAt {
            let elapsed = Date().timeIntervalSince(pendingOutageStartedAt)
            return "Verifying \(Int(min(elapsed, defaultInternetOutageVerificationSeconds).rounded()))s"
        }
        return "Online"
    }

    var unifiConnectionText: String {
        if unifiConnecting {
            return "Working"
        }
        return unifiConnected ? "Connected" : "Not Connected"
    }

    var unifiStatusText: String {
        if unifiConnecting {
            return unifiSpeedTestInProgress ? "Router speed test running" : "Connecting to \(cleanUniFiHostDisplay)"
        }
        if let unifiErrorText {
            if shouldReconnectUniFi, let nextUniFiReconnectAt {
                let delay = max(0, Int(nextUniFiReconnectAt.timeIntervalSince(Date()).rounded()))
                return "\(unifiErrorText) - next retry in \(delay)s; will keep trying"
            }
            return unifiErrorText
        }
        if unifiConnected {
            return "Site \(unifiSnapshot.siteName)"
        }
        return "Not Connected"
    }

    var unifiWanText: String {
        guard unifiConnected else { return "Not Connected" }
        return unifiSnapshot.wanStatus
    }

    var unifiWanDetailText: String {
        guard unifiConnected else { return "Connect to UniFi to view WAN status" }
        return unifiSnapshot.wanDetail
    }

    var unifiClientsText: String {
        guard unifiConnected else { return "Not Connected" }
        return unifiSnapshot.clientCount.map(String.init) ?? "n/a"
    }

    var unifiDevicesText: String {
        guard unifiConnected else { return "Not Connected" }
        guard let devices = unifiSnapshot.deviceCount else { return "Devices n/a" }
        return "\(devices) devices"
    }

    var unifiDevicesShortText: String {
        guard unifiConnected else { return "Not Connected" }
        return unifiSnapshot.deviceCount.map(String.init) ?? "n/a"
    }

    var unifiHealthText: String {
        guard unifiConnected else { return "Not Connected" }
        return unifiSnapshot.healthText
    }

    var unifiHealthColor: Color {
        let value = unifiSnapshot.healthText.lowercased()
        if value.contains("ok") || value.contains("online") || value.contains("active") {
            return .green
        }
        if value == "n/a" {
            return .secondary
        }
        return .orange
    }

    var unifiSpeedTestText: String {
        if unifiSpeedTestInProgress {
            return "Running"
        }
        guard unifiConnected else { return "Not Connected" }
        if let speed = unifiSnapshot.speedTest {
            return speed.summaryText
        }
        return "Not run"
    }

    var unifiSpeedTestDetailText: String {
        if unifiSpeedTestInProgress {
            return unifiSnapshot.speedTest?.statusText ?? "Starting on router"
        }
        guard unifiConnected else { return "Connect to UniFi to run router speed tests" }
        if let speed = unifiSnapshot.speedTest {
            return "\(speed.ranAtText) - \(speed.detailText)"
        }
        return "Router-side benchmark"
    }

    var recentUniFiSpeedTestRows: [UniFiSpeedTest] {
        Array(recentUniFiSpeedTests.prefix(8))
    }

    var unifiRouterSpeedTestDownloadMbps: Double? {
        unifiSnapshot.speedTest?.downloadMbps
    }

    var unifiRouterSpeedTestUploadMbps: Double? {
        unifiSnapshot.speedTest?.uploadMbps
    }

    var unifiLiveDownloadText: String {
        guard unifiConnected else { return "Not Connected" }
        return formatOptionalMbps(unifiSnapshot.liveDownloadBytesPerSecond)
    }

    var unifiLiveUploadText: String {
        guard unifiConnected else { return "Not Connected" }
        return formatOptionalMbps(unifiSnapshot.liveUploadBytesPerSecond)
    }

    var unifiLatencyText: String {
        guard unifiConnected else { return "Not Connected" }
        guard let latency = unifiSnapshot.latencyMilliseconds ?? localRouterPingMilliseconds else { return "n/a" }
        return formatMilliseconds(latency)
    }

    var unifiUptimeText: String {
        guard unifiConnected else { return "Not Connected" }
        guard let uptime = unifiSnapshot.uptimeSeconds else { return "Router uptime n/a" }
        return "Uptime \(formatDuration(uptime))"
    }

    var unifiUptimeShortText: String {
        guard unifiConnected else { return "Not Connected" }
        guard let uptime = unifiSnapshot.uptimeSeconds else { return "n/a" }
        return formatDuration(uptime)
    }

    var unifiTopClients: [UniFiClientSummary] {
        Array(unifiSnapshot.topClients.prefix(6))
    }

    var unifiInfrastructureDevices: [UniFiDeviceSummary] {
        unifiSnapshot.devices
    }

    var unifiInfrastructureRows: [(String, String)] {
        guard !unifiSnapshot.devices.isEmpty else {
            return [("Devices", "n/a")]
        }
        let aps = unifiSnapshot.devices.filter { $0.category == .accessPoint }.count
        let switches = unifiSnapshot.devices.filter { $0.category == .switch }.count
        let gateways = unifiSnapshot.devices.filter { $0.category == .gateway }.count
        return [
            ("Access Points", "\(aps)"),
            ("Switches", "\(switches)"),
            ("Gateways", "\(gateways)"),
            ("Other", "\(max(0, unifiSnapshot.devices.count - aps - switches - gateways))")
        ]
    }

    var unifiBandwidthClients: [UniFiClientSummary] {
        Array(unifiSnapshot.topClients
            .filter {
                (($0.liveDownloadBytesPerSecond ?? 0) + ($0.liveUploadBytesPerSecond ?? 0)) > 0 ||
                (($0.receivedBytes ?? 0) + ($0.sentBytes ?? 0)) > 0
            }
            .sorted {
                (($0.liveDownloadBytesPerSecond ?? 0) + ($0.liveUploadBytesPerSecond ?? 0)) >
                (($1.liveDownloadBytesPerSecond ?? 0) + ($1.liveUploadBytesPerSecond ?? 0))
            }
            .prefix(8))
    }

    var unifiClientTotalDownloadBytesPerSecond: Double {
        unifiBandwidthClients.map { $0.liveDownloadBytesPerSecond ?? 0 }.reduce(0, +)
    }

    var unifiClientTotalUploadBytesPerSecond: Double {
        unifiBandwidthClients.map { $0.liveUploadBytesPerSecond ?? 0 }.reduce(0, +)
    }

    var unifiLatencyAnalysis: LatencyAnalysis {
        guard unifiConnected else {
            return LatencyAnalysis(
                title: "Connect to UniFi",
                detail: "Router latency analysis needs a live UDM Pro connection.",
                color: .secondary,
                icon: "network.slash",
                evidenceRows: [("Status", "Not connected")],
                suspectRows: []
            )
        }

        let latency = unifiSnapshot.latencyMilliseconds
        let recentLatencies = unifiSamples.suffix(60).compactMap(\.latencyMilliseconds)
        let averageLatency = recentLatencies.isEmpty ? nil : recentLatencies.reduce(0, +) / Double(recentLatencies.count)
        let peakLatency = recentLatencies.max()
        let downBps = unifiSnapshot.liveDownloadBytesPerSecond ?? 0
        let upBps = unifiSnapshot.liveUploadBytesPerSecond ?? 0
        let totalBps = downBps + upBps
        let downMbps = downBps * 8 / 1_000_000
        let upMbps = upBps * 8 / 1_000_000
        let cpu = unifiSnapshot.cpuPercent ?? 0
        let memory = unifiSnapshot.memoryPercent ?? 0
        let speedDownMbps = unifiSnapshot.speedTest?.downloadMbps
        let speedUpMbps = unifiSnapshot.speedTest?.uploadMbps
        let downUtilization = speedDownMbps.flatMap { $0 > 0 ? downMbps / $0 : nil }
        let upUtilization = speedUpMbps.flatMap { $0 > 0 ? upMbps / $0 : nil }
        let activeClients = unifiSnapshot.topClients
            .filter { (($0.liveDownloadBytesPerSecond ?? 0) + ($0.liveUploadBytesPerSecond ?? 0)) > 20_000 }
            .prefix(5)
        let suspectRows = activeClients.map { client in
            (client.name, client.liveTrafficText)
        }

        var evidence: [(String, String)] = [
            ("WAN latency", latency.map(formatMilliseconds) ?? "n/a"),
            ("60s avg / peak", "\(averageLatency.map(formatMilliseconds) ?? "n/a") / \(peakLatency.map(formatMilliseconds) ?? "n/a")"),
            ("WAN down / up", "\(formatMbps(downBps)) / \(formatMbps(upBps))"),
            ("Router CPU / memory", "\(formatOptionalPercent(unifiSnapshot.cpuPercent)) / \(formatOptionalPercent(unifiSnapshot.memoryPercent))"),
            ("WAN status", unifiWanText)
        ]
        if let downUtilization {
            evidence.append(("Download utilization", String(format: "%.0f%% of last speed test", downUtilization * 100)))
        }
        if let upUtilization {
            evidence.append(("Upload utilization", String(format: "%.0f%% of last speed test", upUtilization * 100)))
        }

        guard let latency else {
            return LatencyAnalysis(
                title: "No router latency data",
                detail: "The UniFi API did not return WAN latency yet. Refresh the router or run a router speed test.",
                color: .secondary,
                icon: "questionmark.circle",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        let highLatency = latency >= routerHighPingThreshold || latency >= 100
        guard highLatency else {
            return LatencyAnalysis(
                title: "Latency looks normal",
                detail: "UDM Pro WAN latency is below the warning threshold. No active latency culprit is obvious right now.",
                color: .green,
                icon: "checkmark.circle.fill",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows.prefix(3))
            )
        }

        let wanDown = !routerWANIsOnline(unifiSnapshot.wanStatus)
        if wanDown {
            return LatencyAnalysis(
                title: "WAN connection problem",
                detail: "The router reports the WAN is not healthy, so latency is likely upstream of your LAN.",
                color: .red,
                icon: "globe.badge.chevron.backward",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        if cpu >= 85 || memory >= 90 {
            return LatencyAnalysis(
                title: "Router load may be causing latency",
                detail: "UDM Pro CPU or memory is high while latency is elevated. IDS/IPS, heavy routing, or many active clients may be contributing.",
                color: .orange,
                icon: "cpu",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        if (upUtilization ?? 0) >= 0.75 || (speedUpMbps == nil && upMbps >= 25) {
            return LatencyAnalysis(
                title: "Upload saturation likely",
                detail: "High upload use while latency is elevated usually points to bufferbloat or a client saturating upstream bandwidth.",
                color: .orange,
                icon: "arrow.up.forward.circle.fill",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        if (downUtilization ?? 0) >= 0.85 || (speedDownMbps == nil && downMbps >= 300) {
            return LatencyAnalysis(
                title: "Download congestion likely",
                detail: "High WAN receive traffic is present during elevated latency. The listed clients are the best current suspects.",
                color: .orange,
                icon: "arrow.down.forward.circle.fill",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        if totalBps > 100_000, !suspectRows.isEmpty {
            return LatencyAnalysis(
                title: "Client traffic may be contributing",
                detail: "Latency is high and some clients are active, but the router does not look saturated. Check the listed clients first.",
                color: .yellow,
                icon: "person.2.wave.2",
                evidenceRows: evidence,
                suspectRows: Array(suspectRows)
            )
        }

        return LatencyAnalysis(
            title: "Likely upstream or ISP-side latency",
            detail: "Latency is elevated without obvious LAN traffic or router load. This points toward the modem, ISP, or upstream path.",
            color: .orange,
            icon: "cloud.bolt",
            evidenceRows: evidence,
            suspectRows: []
        )
    }

    var unifiGatewayRows: [(String, String)] {
        [
            ("Name", unifiSnapshot.gatewayName ?? "n/a"),
            ("Model", unifiSnapshot.gatewayModel ?? "n/a"),
            ("Version", unifiSnapshot.gatewayVersion ?? "n/a"),
            ("IP", unifiSnapshot.gatewayIPAddress ?? "n/a"),
            ("MAC", unifiSnapshot.gatewayMAC ?? "n/a")
        ]
    }

    var unifiWanRows: [(String, String)] {
        [
            ("Status", unifiWanText),
            ("Detail", unifiWanDetailText),
            ("Latency", unifiLatencyText),
            ("Speed Test", unifiSpeedTestText)
        ]
    }

    var unifiTrafficRows: [(String, String)] {
        [
            ("Live Down", unifiLiveDownloadText),
            ("Live Up", unifiLiveUploadText),
            ("Total Down", formatOptionalData(unifiSnapshot.totalReceivedBytes)),
            ("Total Up", formatOptionalData(unifiSnapshot.totalSentBytes)),
            ("CPU", formatOptionalPercent(unifiSnapshot.cpuPercent)),
            ("Memory", formatOptionalPercent(unifiSnapshot.memoryPercent))
        ]
    }

    var unifiClientRows: [(String, String)] {
        [
            ("Total", unifiClientsText),
            ("Wi-Fi", unifiSnapshot.wifiClientCount.map(String.init) ?? "n/a"),
            ("Wired", unifiSnapshot.wiredClientCount.map(String.init) ?? "n/a"),
            ("Guest", unifiSnapshot.guestClientCount.map(String.init) ?? "n/a"),
            ("UniFi Devices", unifiDevicesShortText)
        ]
    }

    var unifiAPIPathText: String {
        "\(cleanUniFiHostDisplay) - API key uses /proxy/network/integration/v1; login uses /proxy/network/api"
    }

    private var cleanUniFiHostDisplay: String {
        normalizeUniFiBaseURL(unifiConsoleURLInput)?.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? "UniFi console"
    }

    func start() {
        guard timer == nil else { return }
        logger.start()
        applyWebServerSettings()
        applyNetworkWatchPeerDiscoverySettings()
        refreshResolvedAddresses()
        refreshLowMonitorLoads()
        if autoConnectUniFi, credentialStore.load() != nil {
            shouldReconnectUniFi = true
            connectUniFi()
        }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: sampleInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
        unifiFastTimer = Timer.scheduledTimer(withTimeInterval: unifiFastRefreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshUniFiFastMetricsIfNeeded()
            }
        }
    }

    func applySettings() {
        pingHost = pingHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if pingHost.isEmpty {
            pingHost = defaultPingHost
        }
        if !pingTargets.contains(where: { $0.host.caseInsensitiveCompare(pingHost) == .orderedSame }) {
            pingTargets.insert(PingTargetStatus(name: pingHost, host: pingHost), at: 0)
        }
        refreshResolvedAddresses()
        logger.logEvent(kind: .info, source: .mac, message: "Settings updated. Ping host: \(pingHost), high ping threshold: \(Int(highPingThreshold)) ms")
    }

    func saveAlertSettings() {
        let defaults = UserDefaults.standard
        defaults.set(alertOnOutage, forKey: "alerts.macOutage")
        defaults.set(alertOnHighPing, forKey: "alerts.macHighPing")
        defaults.set(alertSoundsEnabled, forKey: "alerts.sounds")
        defaults.set(highPingThreshold, forKey: "alerts.macHighPingThreshold")
        defaults.set(alertOnRouterInternetLoss, forKey: "alerts.routerInternetLoss")
        defaults.set(alertOnRouterHighPing, forKey: "alerts.routerHighPing")
        defaults.set(routerHighPingThreshold, forKey: "alerts.routerHighPingThreshold")
        defaults.set(alertOnRouterZeroThroughput, forKey: "alerts.routerZeroThroughput")
        defaults.set(routerZeroThroughputSeconds, forKey: "alerts.routerZeroThroughputSeconds")
        defaults.set(discordWebhookURLString.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "alerts.discordWebhookURL")
        defaults.set(discordOnMacOutage, forKey: "alerts.discord.macOutage")
        defaults.set(discordOnMacRestored, forKey: "alerts.discord.macRestored")
        defaults.set(discordOnMacHighPing, forKey: "alerts.discord.macHighPing")
        defaults.set(discordOnRouterInternetLoss, forKey: "alerts.discord.routerInternetLoss")
        defaults.set(discordOnRouterHighPing, forKey: "alerts.discord.routerHighPing")
        defaults.set(discordOnRouterZeroThroughput, forKey: "alerts.discord.routerZeroThroughput")
    }

    private func loadAlertSettings() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "alerts.macOutage") != nil {
            alertOnOutage = defaults.bool(forKey: "alerts.macOutage")
        }
        if defaults.object(forKey: "alerts.macHighPing") != nil {
            alertOnHighPing = defaults.bool(forKey: "alerts.macHighPing")
        }
        if defaults.object(forKey: "alerts.sounds") != nil {
            alertSoundsEnabled = defaults.bool(forKey: "alerts.sounds")
        }
        if defaults.object(forKey: "alerts.routerInternetLoss") != nil {
            alertOnRouterInternetLoss = defaults.bool(forKey: "alerts.routerInternetLoss")
        }
        if defaults.object(forKey: "alerts.routerHighPing") != nil {
            alertOnRouterHighPing = defaults.bool(forKey: "alerts.routerHighPing")
        }
        if defaults.object(forKey: "alerts.routerZeroThroughput") != nil {
            alertOnRouterZeroThroughput = defaults.bool(forKey: "alerts.routerZeroThroughput")
        }
        let macThreshold = defaults.double(forKey: "alerts.macHighPingThreshold")
        if macThreshold > 0 {
            highPingThreshold = macThreshold
        }
        let routerThreshold = defaults.double(forKey: "alerts.routerHighPingThreshold")
        if routerThreshold > 0 {
            routerHighPingThreshold = routerThreshold
        }
        let zeroSeconds = defaults.double(forKey: "alerts.routerZeroThroughputSeconds")
        if zeroSeconds > 0 {
            routerZeroThroughputSeconds = zeroSeconds
        }
        discordWebhookURLString = defaults.string(forKey: "alerts.discordWebhookURL") ?? ""
        if defaults.object(forKey: "alerts.discord.macOutage") != nil {
            discordOnMacOutage = defaults.bool(forKey: "alerts.discord.macOutage")
        }
        if defaults.object(forKey: "alerts.discord.macRestored") != nil {
            discordOnMacRestored = defaults.bool(forKey: "alerts.discord.macRestored")
        }
        if defaults.object(forKey: "alerts.discord.macHighPing") != nil {
            discordOnMacHighPing = defaults.bool(forKey: "alerts.discord.macHighPing")
        }
        if defaults.object(forKey: "alerts.discord.routerInternetLoss") != nil {
            discordOnRouterInternetLoss = defaults.bool(forKey: "alerts.discord.routerInternetLoss")
        }
        if defaults.object(forKey: "alerts.discord.routerHighPing") != nil {
            discordOnRouterHighPing = defaults.bool(forKey: "alerts.discord.routerHighPing")
        }
        if defaults.object(forKey: "alerts.discord.routerZeroThroughput") != nil {
            discordOnRouterZeroThroughput = defaults.bool(forKey: "alerts.discord.routerZeroThroughput")
        }
    }

    private func loadWebServerSettings() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "web.enabled") != nil {
            webServerEnabled = defaults.bool(forKey: "web.enabled")
        }
        let savedPort = defaults.integer(forKey: "web.port")
        if (1024...65535).contains(savedPort) {
            webServerPort = savedPort
        }
        networkWatchSharingEnabled = defaults.bool(forKey: "web.shareStatus")
        if defaults.object(forKey: "web.discoverPeers") != nil {
            networkWatchPeerDiscoveryEnabled = defaults.bool(forKey: "web.discoverPeers")
        }
        webServerStatusText = webServerEnabled ? "Web dashboard will start at \(webDashboardURLString)" : "Web dashboard disabled"
    }

    func setWebServerEnabled(_ enabled: Bool) {
        webServerEnabled = enabled
        applyWebServerSettings()
    }

    func setWebServerPort(_ port: Int) {
        webServerPort = min(max(port, 1024), 65535)
        if webServerEnabled {
            applyWebServerSettings()
        } else {
            UserDefaults.standard.set(webServerPort, forKey: "web.port")
            webServerStatusText = "Web dashboard disabled. Next URL: \(webDashboardURLString)"
        }
    }

    func setNetworkWatchSharingEnabled(_ enabled: Bool) {
        networkWatchSharingEnabled = enabled
        applyWebServerSettings()
    }

    func setNetworkWatchPeerDiscoveryEnabled(_ enabled: Bool) {
        networkWatchPeerDiscoveryEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "web.discoverPeers")
        applyNetworkWatchPeerDiscoverySettings()
    }

    func applyNetworkWatchPeerDiscoverySettings() {
        peerBrowser?.stop()
        peerBrowser = nil
        networkWatchPeers = []
        guard networkWatchPeerDiscoveryEnabled else { return }
        let browser = NetworkWatchPeerBrowser { [weak self] peers in
            Task { @MainActor in
                self?.networkWatchPeers = peers
            }
        }
        peerBrowser = browser
        browser.start()
    }

    func applyWebServerSettings() {
        webServerPort = min(max(webServerPort, 1024), 65535)
        UserDefaults.standard.set(webServerEnabled, forKey: "web.enabled")
        UserDefaults.standard.set(webServerPort, forKey: "web.port")
        UserDefaults.standard.set(networkWatchSharingEnabled, forKey: "web.shareStatus")

        webServer?.stop()
        webServer = nil

        guard webServerEnabled else {
            webServerStatusText = "Web dashboard disabled"
            return
        }

        guard let port = UInt16(exactly: webServerPort) else {
            webServerStatusText = "Choose a port from 1024 to 65535"
            return
        }

        let server = LocalStatusWebServer(port: port, advertise: networkWatchSharingEnabled) { [weak self] request in
            await self?.webResponse(request: request) ?? HTTPServerResponse(
                status: "503 Service Unavailable",
                contentType: "text/plain; charset=utf-8",
                body: "Network Watch is not ready."
            )
        }

        do {
            try server.start()
            webServer = server
            let sharingText = networkWatchSharingEnabled ? " Advertised to Network Watch peers." : ""
            webServerStatusText = "Web dashboard running at \(webDashboardURLString).\(sharingText)"
        } catch {
            webServerEnabled = false
            webServerStatusText = "Web dashboard failed: \(error.localizedDescription)"
            logger.logError("Web dashboard failed: \(error.localizedDescription)")
        }
    }

    func openWebDashboard() {
        guard webServerEnabled, let url = URL(string: webDashboardURLString) else { return }
        NSWorkspace.shared.open(url)
    }

    private var webDashboardURLString: String {
        "http://\(primaryLANIPAddress() ?? "127.0.0.1"):\(webServerPort)"
    }

    private func webResponse(request: HTTPServerRequest) async -> HTTPServerResponse {
        if request.method == "POST" {
            handleWebPost(request)
            return HTTPServerResponse(
                status: "200 OK",
                contentType: "text/html; charset=utf-8",
                body: "<!doctype html><meta http-equiv=\"refresh\" content=\"0; url=/\">"
            )
        }

        if request.path == "/status.json" {
            return HTTPServerResponse(
                status: "200 OK",
                contentType: "application/json; charset=utf-8",
                body: webStatusJSON()
            )
        }

        if request.path == "/" || request.path == "/index.html" {
            return HTTPServerResponse(
                status: "200 OK",
                contentType: "text/html; charset=utf-8",
                body: webDashboardHTML()
            )
        }

        return HTTPServerResponse(
            status: "404 Not Found",
            contentType: "text/plain; charset=utf-8",
            body: "Not found"
        )
    }

    private func handleWebPost(_ request: HTTPServerRequest) {
        switch request.path {
        case "/settings":
            applyWebSettings(request.form)
        case "/action":
            handleWebAction(request.form["name"] ?? "")
        default:
            break
        }
    }

    private func applyWebSettings(_ form: [String: String]) {
        if let value = form["pingHost"] {
            pingHost = value
            applySettings()
        }
        alertSoundsEnabled = form["alertSoundsEnabled"] == "on"
        alertOnOutage = form["alertOnOutage"] == "on"
        alertOnHighPing = form["alertOnHighPing"] == "on"
        alertOnRouterInternetLoss = form["alertOnRouterInternetLoss"] == "on"
        alertOnRouterHighPing = form["alertOnRouterHighPing"] == "on"
        alertOnRouterZeroThroughput = form["alertOnRouterZeroThroughput"] == "on"
        discordOnMacOutage = form["discordOnMacOutage"] == "on"
        discordOnMacRestored = form["discordOnMacRestored"] == "on"
        discordOnMacHighPing = form["discordOnMacHighPing"] == "on"
        discordOnRouterInternetLoss = form["discordOnRouterInternetLoss"] == "on"
        discordOnRouterHighPing = form["discordOnRouterHighPing"] == "on"
        discordOnRouterZeroThroughput = form["discordOnRouterZeroThroughput"] == "on"
        let oldSharing = networkWatchSharingEnabled
        networkWatchSharingEnabled = form["networkWatchSharingEnabled"] == "on"
        networkWatchPeerDiscoveryEnabled = form["networkWatchPeerDiscoveryEnabled"] == "on"
        if let value = form["highPingThreshold"], let threshold = Double(value) {
            highPingThreshold = threshold
        }
        if let value = form["routerHighPingThreshold"], let threshold = Double(value) {
            routerHighPingThreshold = threshold
        }
        if let value = form["routerZeroThroughputSeconds"], let seconds = Double(value) {
            routerZeroThroughputSeconds = seconds
        }
        if let value = form["discordWebhookURL"] {
            discordWebhookURLString = value
        }
        UserDefaults.standard.set(networkWatchPeerDiscoveryEnabled, forKey: "web.discoverPeers")
        if oldSharing != networkWatchSharingEnabled {
            applyWebServerSettings()
        } else {
            UserDefaults.standard.set(networkWatchSharingEnabled, forKey: "web.shareStatus")
        }
        saveAlertSettings()
    }

    private func handleWebAction(_ name: String) {
        switch name {
        case "runDownload":
            runFullSpeedTestNow()
        case "runUpload":
            runUploadBenchmarkNow()
        case "toggleFullDownload":
            setFullSpeedMode(!fullSpeedModeEnabled)
        case "toggleFullUpload":
            setFullUploadMode(!fullUploadModeEnabled)
        case "refreshUniFi":
            refreshUniFiStatus()
        case "runUniFiSpeedTest":
            runUniFiSpeedTest()
        case "clearAlert":
            resetOutageState()
        case "testDiscord":
            testDiscordWebhook()
        case "testSound":
            testAlertSound()
        default:
            break
        }
    }

    private func webStatusJSON() -> String {
        let payload: [String: Any] = [
            "updatedAt": ISO8601DateFormatter().string(from: Date()),
            "mac": [
                "online": isOnline,
                "status": macInternetStatusText,
                "connection": macConnectionSummaryText,
                "type": macInterfaceInfo.connectionType,
                "service": macInterfaceInfo.serviceName ?? "",
                "interface": macInterfaceInfo.interfaceName ?? "",
                "ssid": macInterfaceInfo.ssid ?? "",
                "band": macInterfaceInfo.bandText ?? "",
                "channel": macInterfaceInfo.channelText ?? "",
                "auth": macInterfaceInfo.authType ?? "",
                "phyMode": macInterfaceInfo.phyMode ?? "",
                "linkSpeedMbps": macInterfaceInfo.linkSpeedMbps ?? 0,
                "ipv4": macInterfaceInfo.ipv4Address ?? "",
                "router": macInterfaceInfo.routerAddress ?? "",
                "download": downloadText,
                "upload": uploadText,
                "ping": lastPingText,
                "target": pingHost,
                "verification": internetVerificationText,
                "outage": currentOutageText
            ],
            "router": [
                "connected": unifiConnected,
                "wan": unifiWanText,
                "wanDetail": unifiWanDetailText,
                "download": unifiLiveDownloadText,
                "upload": unifiLiveUploadText,
                "latency": unifiLatencyText,
                "latencyAnalysis": [
                    "title": unifiLatencyAnalysis.title,
                    "detail": unifiLatencyAnalysis.detail,
                    "evidence": Dictionary(uniqueKeysWithValues: unifiLatencyAnalysis.evidenceRows),
                    "suspects": Dictionary(uniqueKeysWithValues: unifiLatencyAnalysis.suspectRows)
                ],
                "clients": unifiClientsText,
                "uptime": unifiUptimeShortText,
                "infrastructure": [
                    "summary": Dictionary(uniqueKeysWithValues: unifiInfrastructureRows),
                    "devices": unifiInfrastructureDevices.map { device in
                        [
                            "name": device.name,
                            "category": device.categoryText,
                            "type": device.type,
                            "status": device.statusText,
                            "model": device.model ?? "",
                            "ip": device.ipAddress ?? "",
                            "mac": device.macAddress ?? "",
                            "firmware": device.version ?? "",
                            "uptime": device.uptimeText,
                            "liveThroughput": device.liveThroughputText,
                            "totalTraffic": device.totalTrafficText,
                            "clients": device.clientText,
                            "experience": device.experienceText,
                            "load": device.resourceText,
                            "radios": device.radioDetails
                        ]
                    }
                ],
                "bandwidthClients": unifiBandwidthClients.map { client in
                    [
                        "name": client.name,
                        "detail": client.detail,
                        "downloadMbps": (client.liveDownloadBytesPerSecond ?? 0) * 8 / 1_000_000,
                        "uploadMbps": (client.liveUploadBytesPerSecond ?? 0) * 8 / 1_000_000
                    ]
                }
            ],
            "events": Array(filteredEvents.prefix(12).map { event in
                [
                    "time": event.date.formatted(date: .omitted, time: .standard),
                    "source": event.source.label,
                    "kind": "\(event.kind)",
                    "message": event.message
                ]
            }),
            "networkWatch": [
                "sharingEnabled": networkWatchSharingEnabled,
                "discoveryEnabled": networkWatchPeerDiscoveryEnabled,
                "dashboardURL": webDashboardURLString,
                "peers": networkWatchPeers.map { peer in
                    [
                        "name": peer.name,
                        "macStatus": peer.macStatus,
                        "macPing": peer.macPing,
                        "macDownload": peer.macDownload,
                        "macUpload": peer.macUpload,
                        "routerStatus": peer.routerStatus,
                        "routerLatency": peer.routerLatency,
                        "routerDownload": peer.routerDownload,
                        "routerUpload": peer.routerUpload,
                        "lastSeen": peer.lastSeen.formatted(date: .omitted, time: .standard)
                    ]
                }
            ]
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) else {
            return "{}"
        }
        return String(decoding: data, as: UTF8.self)
    }

    private func webDashboardHTML() -> String {
        let pingClass = (lastPingMilliseconds ?? 9999) >= highPingThreshold ? "warn" : "ok"
        let macRows = htmlRows(macConnectionPrimaryRows + macConnectionWiFiRows + macConnectionNetworkRows)
        let routerRows = htmlRows(unifiGatewayRows + unifiWanRows + unifiTrafficRows + unifiClientRows)
        let pingTargetRows = htmlRows(pingTargets.map { ($0.name, "\($0.rttText) - \($0.displayAddress)") })
        let macSpeedRows = htmlRows([
            ("Download", downloadText),
            ("Upload", uploadText),
            ("60s Avg Down", averageDownloadText),
            ("60s Peak Down", peakDownloadText),
            ("Full Down Data", fullLoadDataText),
            ("Full Up Data", fullUploadDataText)
        ])
        let routerSpeedRows = htmlRows([
            ("Status", unifiSpeedTestText),
            ("Detail", unifiSpeedTestDetailText)
        ])
        let topClientRows = htmlRows(unifiTopClients.map { ($0.name, $0.trafficText) })
        let infrastructureSummaryRows = htmlRows(unifiInfrastructureRows)
        let infrastructureRows = htmlDeviceRows(unifiInfrastructureDevices)
        let peerRows = htmlPeerRows(networkWatchPeers)
        let latencyAnalysis = unifiLatencyAnalysis
        let latencyRows = htmlRows(latencyAnalysis.evidenceRows)
        let latencySuspectRows = htmlRows(latencyAnalysis.suspectRows)
        let bandwidthRows = htmlBandwidthRows(
            clients: unifiBandwidthClients,
            totalDownload: unifiClientTotalDownloadBytesPerSecond,
            totalUpload: unifiClientTotalUploadBytesPerSecond
        )
        let recentEventsHTML = filteredEvents.map { event in
            "<div class=\"event\"><span class=\"pill\">\(htmlEscape(event.source.label))</span><strong>\(htmlEscape(event.message))</strong><div class=\"muted\">\(htmlEscape(event.date.formatted(date: .omitted, time: .standard)))</div></div>"
        }.joined()

        return """
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width,initial-scale=1">
          <title>Network Watch</title>
          <style>
            *{box-sizing:border-box}body{margin:0;background:linear-gradient(135deg,#0b1020,#24103d,#471d70);color:#e5e7eb;font:15px -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
            header{position:sticky;top:0;z-index:2;backdrop-filter:blur(18px);background:rgba(15,23,42,.78);border-bottom:1px solid rgba(255,255,255,.12);padding:18px 28px}
            main{max-width:1220px;margin:0 auto;padding:22px 28px 40px}h1{margin:0;font-size:30px}h2{font-size:18px;margin:0 0 14px}h3{font-size:15px;margin:18px 0 8px;color:#cbd5e1}
            nav{display:flex;gap:8px;flex-wrap:wrap;margin-top:14px}nav a,.button,button{color:#e5e7eb;text-decoration:none;background:rgba(255,255,255,.10);border:1px solid rgba(255,255,255,.18);border-radius:8px;padding:8px 11px;font:inherit;cursor:pointer}
            nav a:hover,.button:hover,button:hover{background:rgba(255,255,255,.18)}.muted{color:#9ca3af}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:14px;margin:14px 0}
            section{scroll-margin-top:112px;margin-bottom:24px}.card{background:rgba(31,41,55,.78);border:1px solid rgba(255,255,255,.16);border-radius:8px;padding:16px;box-shadow:0 14px 30px rgba(0,0,0,.24)}
            .metric .value{font-size:28px;font-weight:750;margin:6px 0}.ok{color:#22c55e}.warn{color:#f59e0b}.bad{color:#ef4444}.blue{color:#60a5fa}.orange{color:#fb923c}.purple{color:#c084fc}
            table{width:100%;border-collapse:collapse}td{border-top:1px solid rgba(255,255,255,.12);padding:8px 0;vertical-align:top}td:last-child{text-align:right;color:#f9fafb;word-break:break-word}
            .event{border-top:1px solid rgba(255,255,255,.12);padding:10px 0}.pill{font-size:12px;color:#111827;background:#93c5fd;border-radius:999px;padding:2px 8px;margin-right:6px}
            .actions{display:flex;gap:8px;flex-wrap:wrap}.formgrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:10px 18px}.field{display:flex;flex-direction:column;gap:5px}
            input[type=text],input[type=password],input[type=number]{width:100%;background:#111827;color:#f9fafb;border:1px solid #4b5563;border-radius:8px;padding:8px}label{color:#d1d5db}
            a{color:#93c5fd}.wide{grid-column:1/-1}
          </style>
        </head>
        <body>
        <header>
          <h1>Network Watch</h1>
          <div class="muted">LAN dashboard at \(htmlEscape(webDashboardURLString)) · <a href="/status.json">status.json</a></div>
          <nav><a href="#overview">Overview</a><a href="#mac">Mac</a><a href="#unifi">UniFi</a><a href="#peers">Peers</a><a href="#events">Events</a><a href="#settings">Settings</a></nav>
        </header>
        <main>
          <section id="overview">
            <div class="grid">
              \(htmlMetricCard(title: "Mac Internet", value: macInternetStatusText, detail: macConnectionDetailText, colorClass: isOnline ? "ok" : "bad"))
              \(htmlMetricCard(title: "Mac Ping", value: lastPingText, detail: "Target \(pingHost)", colorClass: pingClass))
              \(htmlMetricCard(title: "Download", value: downloadText, detail: downloadDetailText, colorClass: "blue"))
              \(htmlMetricCard(title: "Upload", value: uploadText, detail: "Current upload throughput", colorClass: "orange"))
              \(htmlMetricCard(title: "UniFi", value: unifiConnectionText, detail: unifiStatusText, colorClass: unifiConnected ? "ok" : "bad"))
              \(htmlMetricCard(title: "Router Ping", value: unifiLatencyText, detail: unifiUptimeText, colorClass: "ok"))
              \(htmlMetricCard(title: "Router Down", value: unifiLiveDownloadText, detail: "WAN receive rate", colorClass: "blue"))
              \(htmlMetricCard(title: "Router Up", value: unifiLiveUploadText, detail: "WAN transmit rate", colorClass: "orange"))
            </div>
            <div class="card"><h2>Actions</h2><div class="actions">
              \(htmlActionButton("Run Mac Download Test", action: "runDownload"))
              \(htmlActionButton("Run Mac Upload Test", action: "runUpload"))
              \(htmlActionButton(fullSpeedModeEnabled ? "Stop Full Download" : "Start Full Download", action: "toggleFullDownload"))
              \(htmlActionButton(fullUploadModeEnabled ? "Stop Full Upload" : "Start Full Upload", action: "toggleFullUpload"))
              \(htmlActionButton("Clear Alert", action: "clearAlert"))
            </div></div>
          </section>

          <section id="mac">
            <h2>Mac</h2>
            <div class="grid">
              <div class="card"><h2>Mac Connection</h2>\(macRows)</div>
              <div class="card"><h2>Ping Targets</h2>\(pingTargetRows)</div>
              <div class="card"><h2>Speed</h2>\(macSpeedRows)</div>
            </div>
          </section>

          <section id="unifi">
            <h2>UniFi</h2>
            <div class="grid">
              <div class="card"><h2>Router Details</h2>\(routerRows)</div>
              <div class="card"><h2>UniFi Devices</h2>\(infrastructureSummaryRows)\(infrastructureRows)</div>
              <div class="card"><h2>Latency Analysis</h2><div class="value warn">\(htmlEscape(latencyAnalysis.title))</div><p class="muted">\(htmlEscape(latencyAnalysis.detail))</p>\(latencyRows)<h3>Likely contributing clients</h3>\(latencySuspectRows)</div>
              <div class="card"><h2>Bandwidth by Device</h2><p class="muted">Upload share is often the latency clue.</p>\(bandwidthRows)</div>
              <div class="card"><h2>Speed Test</h2>\(routerSpeedRows)<div class="actions">\(htmlActionButton("Refresh UniFi", action: "refreshUniFi"))\(htmlActionButton("Run Router Speed Test", action: "runUniFiSpeedTest"))</div></div>
              <div class="card"><h2>Top Clients</h2>\(topClientRows)</div>
            </div>
          </section>

          <section id="peers">
            <h2>Network Watch Devices</h2>
            <div class="grid">
              <div class="card wide"><h2>Other Monitors</h2>\(peerRows)</div>
            </div>
          </section>

          <section id="events" class="card">
            <h2>Recent Events</h2><p class="muted">Showing \(filteredEvents.count) events from this session. Full log: events.log.</p>
            \(recentEventsHTML.isEmpty ? "<div class=\"muted\">No events this session.</div>" : recentEventsHTML)
          </section>

          <section id="settings" class="card">
            <h2>Settings</h2>
            <form method="post" action="/settings">
              <h3>Ping Target</h3>
              <div class="formgrid">\(htmlTextInput("Ping host", name: "pingHost", value: pingHost))</div>
              <h3>Network Watch LAN</h3>
              <div class="formgrid">
                \(htmlCheckbox("Share this Mac with Network Watch peers", name: "networkWatchSharingEnabled", checked: networkWatchSharingEnabled))
                \(htmlCheckbox("Discover other Network Watch devices", name: "networkWatchPeerDiscoveryEnabled", checked: networkWatchPeerDiscoveryEnabled))
              </div>
              <h3>Mac Alerts</h3>
              <div class="formgrid">
                \(htmlCheckbox("Play alert sounds", name: "alertSoundsEnabled", checked: alertSoundsEnabled))
                \(htmlCheckbox("macOS notification: internet outage", name: "alertOnOutage", checked: alertOnOutage))
                \(htmlCheckbox("macOS notification: high ping", name: "alertOnHighPing", checked: alertOnHighPing))
                \(htmlNumberInput("High ping threshold ms", name: "highPingThreshold", value: Int(highPingThreshold)))
              </div>
              <h3>Router Alerts</h3>
              <div class="formgrid">
                \(htmlCheckbox("macOS notification: router internet loss", name: "alertOnRouterInternetLoss", checked: alertOnRouterInternetLoss))
                \(htmlCheckbox("macOS notification: router high ping", name: "alertOnRouterHighPing", checked: alertOnRouterHighPing))
                \(htmlCheckbox("macOS notification: router zero throughput", name: "alertOnRouterZeroThroughput", checked: alertOnRouterZeroThroughput))
                \(htmlNumberInput("Router high ping threshold ms", name: "routerHighPingThreshold", value: Int(routerHighPingThreshold)))
                \(htmlNumberInput("Zero throughput seconds", name: "routerZeroThroughputSeconds", value: Int(routerZeroThroughputSeconds)))
              </div>
              <h3>Discord Webhooks</h3>
              <div class="formgrid">
                \(htmlPasswordInput("Discord webhook URL", name: "discordWebhookURL", value: discordWebhookURLString))
                \(htmlCheckbox("Send Mac internet outage", name: "discordOnMacOutage", checked: discordOnMacOutage))
                \(htmlCheckbox("Send Mac internet restored", name: "discordOnMacRestored", checked: discordOnMacRestored))
                \(htmlCheckbox("Send Mac high ping", name: "discordOnMacHighPing", checked: discordOnMacHighPing))
                \(htmlCheckbox("Send router internet loss", name: "discordOnRouterInternetLoss", checked: discordOnRouterInternetLoss))
                \(htmlCheckbox("Send router high ping", name: "discordOnRouterHighPing", checked: discordOnRouterHighPing))
                \(htmlCheckbox("Send router zero throughput", name: "discordOnRouterZeroThroughput", checked: discordOnRouterZeroThroughput))
              </div>
              <p><button type="submit">Save Settings</button></p>
            </form>
            <div class="actions">\(htmlActionButton("Test Discord", action: "testDiscord"))\(htmlActionButton("Test Alert Sound", action: "testSound"))</div>
            <p class="muted">Web server controls and UniFi credentials stay in the Mac app.</p>
          </section>
        </main>
        </body>
        </html>
        """
    }

    private func htmlRows(_ rows: [(String, String)]) -> String {
        let visibleRows = rows.isEmpty ? [("Status", "n/a")] : rows
        return "<table>" + visibleRows.map { label, value in
            "<tr><td>\(htmlEscape(label))</td><td>\(htmlEscape(value))</td></tr>"
        }.joined() + "</table>"
    }

    private func htmlDeviceRows(_ devices: [UniFiDeviceSummary]) -> String {
        guard !devices.isEmpty else {
            return "<div class=\"muted\">No UniFi infrastructure devices reported yet.</div>"
        }
        return devices.map { device in
            let detail = [
                device.model,
                device.ipAddress,
                device.version
            ].compactMap { value in
                guard let value, !value.isEmpty else { return nil }
                return value
            }.joined(separator: " - ")
            return """
            <div class="event">
              <strong>\(htmlEscape(device.name))</strong>
              <span class="pill">\(htmlEscape(device.categoryText))</span>
              <div class="muted">\(htmlEscape(device.statusText)) · \(htmlEscape(detail.isEmpty ? "details unavailable" : detail)) · uptime \(htmlEscape(device.uptimeText))</div>
              \(htmlRows([
                ("Live", device.liveThroughputText),
                ("Total", device.totalTrafficText),
                ("Clients", device.clientText),
                ("Experience", device.experienceText),
                ("Load", device.resourceText)
              ] + device.radioDetails.prefix(3).enumerated().map { index, radio in
                (index == 0 ? "Radios" : "", radio)
              })
              )
            </div>
            """
        }.joined()
    }

    private func htmlPeerRows(_ peers: [NetworkWatchPeer]) -> String {
        guard !peers.isEmpty else {
            return "<div class=\"muted\">\(networkWatchPeerDiscoveryEnabled ? "No other Network Watch devices found yet." : "Peer discovery is disabled.")</div>"
        }
        return peers.map { peer in
            """
            <div class="event">
              <strong>\(htmlEscape(peer.name))</strong>
              <div class="muted">Last seen \(htmlEscape(peer.lastSeen.formatted(date: .omitted, time: .standard)))</div>
              \(htmlRows(peer.rows))
            </div>
            """
        }.joined()
    }

    private func htmlBandwidthRows(clients: [UniFiClientSummary], totalDownload: Double, totalUpload: Double) -> String {
        guard !clients.isEmpty else {
            return "<div class=\"muted\">No live client bandwidth reported by UniFi yet.</div>"
        }
        return clients.map { client in
            let down = client.liveDownloadBytesPerSecond ?? 0
            let up = client.liveUploadBytesPerSecond ?? 0
            let downPercent = totalDownload > 0 ? down / totalDownload : 0
            let upPercent = totalUpload > 0 ? up / totalUpload : 0
            return """
            <div class="event">
              <strong>\(htmlEscape(client.name))</strong>
              <div class="muted">\(htmlEscape(client.detail))</div>
              \(htmlShareBar(label: "Down", value: down, percent: downPercent, color: "#60a5fa"))
              \(htmlShareBar(label: "Up", value: up, percent: upPercent, color: "#fb923c"))
            </div>
            """
        }.joined()
    }

    private func htmlShareBar(label: String, value: Double, percent: Double, color: String) -> String {
        let width = max(0, min(100, Int((percent * 100).rounded())))
        return """
        <div class="muted">\(label) \(String(format: "%.1f Mbps", value * 8 / 1_000_000)) · \(width)%</div>
        <div style="height:8px;background:rgba(255,255,255,.12);border-radius:999px;overflow:hidden;margin:4px 0 8px">
          <div style="height:8px;width:\(width)%;background:\(color);border-radius:999px"></div>
        </div>
        """
    }

    private func htmlMetricCard(title: String, value: String, detail: String, colorClass: String) -> String {
        "<div class=\"card metric\"><h2>\(htmlEscape(title))</h2><div class=\"value \(colorClass)\">\(htmlEscape(value))</div><div class=\"muted\">\(htmlEscape(detail))</div></div>"
    }

    private func htmlActionButton(_ title: String, action: String) -> String {
        "<form method=\"post\" action=\"/action\"><input type=\"hidden\" name=\"name\" value=\"\(htmlEscape(action))\"><button type=\"submit\">\(htmlEscape(title))</button></form>"
    }

    private func htmlCheckbox(_ title: String, name: String, checked: Bool) -> String {
        "<label><input type=\"checkbox\" name=\"\(htmlEscape(name))\" \(checked ? "checked" : "")> \(htmlEscape(title))</label>"
    }

    private func htmlNumberInput(_ title: String, name: String, value: Int) -> String {
        "<label class=\"field\"><span>\(htmlEscape(title))</span><input type=\"number\" name=\"\(htmlEscape(name))\" value=\"\(value)\"></label>"
    }

    private func htmlTextInput(_ title: String, name: String, value: String) -> String {
        "<label class=\"field\"><span>\(htmlEscape(title))</span><input type=\"text\" name=\"\(htmlEscape(name))\" value=\"\(htmlEscape(value))\"></label>"
    }

    private func htmlPasswordInput(_ title: String, name: String, value: String) -> String {
        "<label class=\"field wide\"><span>\(htmlEscape(title))</span><input type=\"password\" name=\"\(htmlEscape(name))\" value=\"\(htmlEscape(value))\"></label>"
    }

    private func htmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    func saveUniFiCredentialsNow() {
        guard saveUniFiCredentials else { return }
        let profile = credentialStore.save(
            consoleURL: unifiConsoleURLInput,
            site: unifiSiteInput,
            username: unifiUsernameInput,
            password: unifiPasswordInput,
            apiKey: unifiAPIKeyInput
        )
        savedUniFiProfiles = credentialStore.loadProfiles()
        selectedUniFiProfileID = profile.id
        autoConnectUniFi = true
        credentialStore.autoConnectEnabled = true
        recordEvent(.info, "UniFi credentials saved locally", source: .unifi)
    }

    func forgetUniFiCredentials() {
        credentialStore.clear()
        savedUniFiProfiles = []
        selectedUniFiProfileID = ""
        autoConnectUniFi = false
        saveUniFiCredentials = false
        unifiPasswordInput = ""
        unifiAPIKeyInput = ""
        recordEvent(.info, "Saved UniFi credentials removed", source: .unifi)
    }

    func selectSavedUniFiProfile() {
        guard !selectedUniFiProfileID.isEmpty,
              let profile = savedUniFiProfiles.first(where: { $0.id == selectedUniFiProfileID }) else {
            return
        }
        applyUniFiProfile(profile)
        credentialStore.defaultProfileID = profile.id
        if unifiConnected {
            disconnectUniFi(manual: false)
        }
    }

    func updateUniFiAutoConnectSetting() {
        credentialStore.autoConnectEnabled = autoConnectUniFi
        if autoConnectUniFi {
            shouldReconnectUniFi = true
            if !unifiConnected && !unifiConnecting {
                scheduleUniFiReconnect(reason: "auto-connect enabled")
            }
        }
    }

    private func loadSavedUniFiCredentials() {
        savedUniFiProfiles = credentialStore.loadProfiles()
        guard let saved = credentialStore.load() else { return }
        applyUniFiProfile(saved)
        selectedUniFiProfileID = saved.id
        saveUniFiCredentials = true
    }

    private func applyUniFiProfile(_ profile: SavedUniFiCredentials) {
        unifiConsoleURLInput = profile.consoleURL
        unifiSiteInput = profile.site.isEmpty ? "default" : profile.site
        unifiUsernameInput = profile.username
        unifiPasswordInput = profile.password
        unifiAPIKeyInput = profile.apiKey
    }

    private func scheduleUniFiReconnect(reason: String) {
        guard shouldReconnectUniFi else { return }
        guard normalizeUniFiBaseURL(unifiConsoleURLInput) != nil else { return }
        let username = unifiUsernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = unifiAPIKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!username.isEmpty && !unifiPasswordInput.isEmpty) || !apiKey.isEmpty else { return }

        unifiReconnectAttempt += 1
        let delay = min(unifiReconnectMaxDelay, unifiReconnectBaseDelay * pow(2, Double(min(unifiReconnectAttempt - 1, 4))))
        nextUniFiReconnectAt = Date().addingTimeInterval(delay)
        lastStatusLine = "UniFi disconnected - next retry in \(Int(delay))s; will keep trying"
        recordEvent(.info, "UniFi reconnect scheduled in \(Int(delay))s and will keep trying: \(reason)", source: .unifi)
    }

    private func processUniFiReconnectIfNeeded(now: Date) {
        guard shouldReconnectUniFi,
              !unifiConnected,
              !unifiConnecting,
              !unifiSpeedTestInProgress,
              let nextUniFiReconnectAt,
              now >= nextUniFiReconnectAt else {
            return
        }
        self.nextUniFiReconnectAt = nil
        lastStatusLine = "Retrying UniFi router connection"
        connectUniFi()
    }

    func connectUniFi() {
        guard !unifiConnecting else { return }
        guard let baseURL = normalizeUniFiBaseURL(unifiConsoleURLInput) else {
            unifiErrorText = "Enter a valid UniFi console URL"
            return
        }
        let username = unifiUsernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = unifiPasswordInput
        let apiKey = unifiAPIKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!username.isEmpty && !password.isEmpty) || !apiKey.isEmpty else {
            unifiErrorText = "Enter UniFi username/password or an API key"
            return
        }

        let site = cleanUniFiSite()
        let client = UniFiClient(baseURL: baseURL, site: site, apiKey: apiKey.isEmpty ? nil : apiKey)
        unifiClient = client
        unifiConnecting = true
        shouldReconnectUniFi = true
        nextUniFiReconnectAt = nil
        unifiErrorText = nil
        lastStatusLine = "Connecting to UniFi router"
        recordEvent(.info, "UniFi connect started: \(baseURL.host() ?? baseURL.absoluteString)", source: .unifi)

        Task { [weak self] in
            do {
                let snapshot: UniFiSnapshot
                if username.isEmpty || password.isEmpty {
                    snapshot = try await client.snapshot()
                } else {
                    snapshot = try await client.login(username: username, password: password)
                }
                await MainActor.run {
                    self?.recordUniFiSnapshot(snapshot)
                    self?.unifiConnected = true
                    self?.unifiConnecting = false
                    self?.unifiErrorText = nil
                    self?.lastUniFiRefreshAt = Date()
                    self?.unifiReconnectAttempt = 0
                    self?.nextUniFiReconnectAt = nil
                    self?.lastStatusLine = "UniFi router connected"
                    if self?.saveUniFiCredentials == true {
                        self?.saveUniFiCredentialsNow()
                    }
                    self?.recordEvent(.info, "UniFi connected: site \(snapshot.siteName)", source: .unifi)
                }
            } catch {
                await MainActor.run {
                    self?.unifiConnected = false
                    self?.unifiConnecting = false
                    self?.unifiErrorText = error.localizedDescription
                    self?.lastStatusLine = "UniFi connection failed"
                    self?.recordEvent(.error, "UniFi connection failed: \(error.localizedDescription)", source: .unifi)
                    self?.scheduleUniFiReconnect(reason: "connection failed")
                }
            }
        }
    }

    func disconnectUniFi(manual: Bool = true) {
        unifiClient = nil
        unifiConnected = false
        unifiConnecting = false
        unifiRefreshInProgress = false
        unifiFastRefreshInProgress = false
        unifiSpeedTestInProgress = false
        unifiSnapshot = .empty
        unifiErrorText = nil
        lastUniFiRefreshAt = nil
        lastUniFiFastRefreshAt = nil
        if manual {
            shouldReconnectUniFi = false
            nextUniFiReconnectAt = nil
            unifiReconnectAttempt = 0
            autoConnectUniFi = false
            credentialStore.autoConnectEnabled = false
        }
        recordEvent(.info, "UniFi disconnected", source: .unifi)
    }

    func refreshUniFiStatus() {
        refreshUniFiStatus(recordEvent: true)
    }

    private func refreshUniFiStatus(recordEvent shouldRecordEvent: Bool) {
        guard let client = unifiClient else {
            unifiErrorText = "Connect to UniFi first"
            if shouldReconnectUniFi {
                scheduleUniFiReconnect(reason: "router client missing")
            }
            return
        }
        guard !unifiConnecting, !unifiRefreshInProgress else { return }
        unifiRefreshInProgress = true
        if shouldRecordEvent {
            unifiConnecting = true
        }
        unifiErrorText = nil

        Task { [weak self] in
            do {
                let snapshot = try await client.snapshot()
                await MainActor.run {
                    self?.unifiRefreshInProgress = false
                    self?.recordUniFiSnapshot(snapshot)
                    self?.unifiConnected = true
                    self?.unifiConnecting = false
                    self?.unifiErrorText = nil
                    self?.lastUniFiRefreshAt = Date()
                    self?.unifiReconnectAttempt = 0
                    self?.nextUniFiReconnectAt = nil
                    if shouldRecordEvent {
                        self?.recordEvent(.info, "UniFi status refreshed", source: .unifi)
                    }
                }
            } catch {
                await MainActor.run {
                    self?.unifiRefreshInProgress = false
                    self?.unifiConnected = false
                    self?.unifiConnecting = false
                    self?.unifiErrorText = error.localizedDescription
                    self?.scheduleUniFiReconnect(reason: "refresh failed")
                    if shouldRecordEvent {
                        self?.recordEvent(.error, "UniFi refresh failed: \(error.localizedDescription)", source: .unifi)
                    }
                }
            }
        }
    }

    private func refreshUniFiFastMetricsIfNeeded() {
        guard unifiConnected,
              !unifiConnecting,
              !unifiRefreshInProgress,
              !unifiFastRefreshInProgress,
              !unifiSpeedTestInProgress,
              let client = unifiClient else {
            return
        }
        let now = Date()
        if let lastUniFiFastRefreshAt, now.timeIntervalSince(lastUniFiFastRefreshAt) < unifiFastRefreshInterval {
            return
        }
        lastUniFiFastRefreshAt = now
        unifiFastRefreshInProgress = true
        let current = unifiSnapshot

        Task { [weak self] in
            do {
                let snapshot = try await client.fastMetricsSnapshot(current: current)
                await MainActor.run {
                    self?.unifiFastRefreshInProgress = false
                    self?.recordUniFiSnapshot(snapshot, logSnapshot: false)
                    self?.unifiConnected = true
                    self?.unifiErrorText = nil
                }
            } catch {
                await MainActor.run {
                    self?.unifiFastRefreshInProgress = false
                }
            }
        }
    }

    func runUniFiSpeedTest() {
        guard let client = unifiClient else {
            unifiErrorText = "Connect to UniFi first"
            return
        }
        guard !unifiSpeedTestInProgress else { return }
        unifiSpeedTestInProgress = true
        unifiConnecting = true
        unifiErrorText = nil
        lastStatusLine = "Running UniFi router speed test"
        recordEvent(.info, "UniFi router speed test started", source: .unifi)

        Task { [weak self] in
            do {
                let speed = try await client.runSpeedTest()
                let snapshot = try await client.snapshot(speedTest: speed)
                await MainActor.run {
                    self?.recordUniFiSnapshot(snapshot)
                    self?.unifiSpeedTestInProgress = false
                    self?.unifiConnecting = false
                    self?.unifiConnected = true
                    self?.lastUniFiRefreshAt = Date()
                    self?.lastStatusLine = "UniFi router speed test complete"
                    self?.recordEvent(.info, "UniFi speed test: \(speed.summaryText)", source: .unifi)
                }
            } catch {
                await MainActor.run {
                    self?.unifiSpeedTestInProgress = false
                    self?.unifiConnecting = false
                    self?.unifiErrorText = error.localizedDescription
                    self?.lastStatusLine = "UniFi speed test failed"
                    self?.recordEvent(.error, "UniFi speed test failed: \(error.localizedDescription)", source: .unifi)
                }
            }
        }
    }

    func runUniFiPing() {
        runUniFiDiagnostic(command: .ping)
    }

    func runUniFiTraceroute() {
        unifiDiagnosticErrorText = "Router traceroute is not exposed by this UniFi API version. Use Mac traceroute in Tools."
        unifiDiagnosticOutput = ""
    }

    private func runUniFiDiagnostic(command: UniFiDiagnosticCommand) {
        guard let client = unifiClient else {
            unifiDiagnosticErrorText = "Connect to UniFi first"
            return
        }
        let target = unifiDiagnosticTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            unifiDiagnosticErrorText = "Enter a diagnostic target"
            return
        }
        guard !unifiDiagnosticInProgress else { return }
        unifiDiagnosticInProgress = true
        unifiDiagnosticErrorText = nil
        unifiDiagnosticOutput = "Running \(command.label.lowercased()) from router to \(target)..."

        Task { [weak self] in
            do {
                let result = try await client.runDiagnostic(command: command, target: target)
                await MainActor.run {
                    self?.unifiDiagnosticInProgress = false
                    self?.unifiDiagnosticOutput = result.output
                    self?.logger.logUniFiDiagnostic(result)
                    self?.recordEvent(.info, "UniFi \(command.label.lowercased()) complete: \(target)", source: .unifi)
                }
            } catch {
                await MainActor.run {
                    self?.unifiDiagnosticInProgress = false
                    self?.unifiDiagnosticErrorText = error.localizedDescription
                    self?.unifiDiagnosticOutput = ""
                    self?.recordEvent(.error, "UniFi \(command.label.lowercased()) failed: \(error.localizedDescription)", source: .unifi)
                }
            }
        }
    }

    func runRouterClientTest() {
        guard !routerClientTestInProgress else { return }
        routerClientTestInProgress = true
        routerClientTestResultText = "Testing"
        routerClientTestDetailText = "Checking latency to the router and local API transfer path."

        let host = normalizeUniFiBaseURL(unifiConsoleURLInput)?.host() ?? "192.168.1.1"
        let url = normalizeUniFiBaseURL(unifiConsoleURLInput) ?? URL(string: "https://192.168.1.1")!
        Task { [weak self] in
            let result = await RouterClientLinkTestRunner.run(host: host, baseURL: url, timeout: 15)
            await MainActor.run {
                self?.routerClientTestInProgress = false
                let pingText = result.ping.milliseconds.map { self?.formatMilliseconds($0) ?? "\(Int($0)) ms" } ?? "timeout"
                let transferText = result.transfer.summaryText
                self?.routerClientTestResultText = "\(pingText) / \(transferText)"
                self?.routerClientTestDetailText = result.detail
                self?.logger.logRouterClientTest(host: host, ping: result.ping, transfer: result.transfer)
                self?.recordEvent(result.timedOut ? .error : .info, "Router link test: \(pingText), \(transferText)", source: .unifi)
            }
        }
    }

    private func recordUniFiSnapshot(_ snapshot: UniFiSnapshot, logSnapshot: Bool = true) {
        let snapshot = enrichClientRates(snapshot)
        unifiSnapshot = snapshot
        if let speed = snapshot.speedTest, speed.hasMeasuredThroughput {
            if recentUniFiSpeedTests.first?.signature != speed.signature {
                recentUniFiSpeedTests.insert(speed, at: 0)
                logger.logUniFiSpeedTest(speed)
                if recentUniFiSpeedTests.count > 20 {
                    recentUniFiSpeedTests.removeLast(recentUniFiSpeedTests.count - 20)
                }
            }
        }
        let sample = UniFiSample(
            date: Date(),
            downloadBytesPerSecond: snapshot.liveDownloadBytesPerSecond ?? 0,
            uploadBytesPerSecond: snapshot.liveUploadBytesPerSecond ?? 0,
            latencyMilliseconds: snapshot.latencyMilliseconds ?? localRouterPingMilliseconds,
            clientCount: snapshot.clientCount,
            wanStatus: snapshot.wanStatus
        )
        unifiSamples.append(sample)
        if unifiSamples.count > 1200 {
            unifiSamples.removeFirst(unifiSamples.count - 1200)
        }
        if logSnapshot {
            logger.logUniFiSnapshot(snapshot, sample: sample)
        }
        evaluateRouterAlerts(sample: sample)
    }

    private func enrichClientRates(_ snapshot: UniFiSnapshot) -> UniFiSnapshot {
        guard !snapshot.topClients.isEmpty else { return snapshot }
        let now = Date()
        var enriched = snapshot
        enriched.topClients = snapshot.topClients.map { client in
            var updated = client
            let key = (client.macAddress ?? client.id).lowercased()
            let rx = client.receivedBytes
            let tx = client.sentBytes
            if let previous = previousUniFiClientCounters[key],
               let rx,
               let tx {
                let elapsed = max(now.timeIntervalSince(previous.date), 0.1)
                if updated.liveDownloadBytesPerSecond == nil, rx >= previous.receivedBytes {
                    updated.liveDownloadBytesPerSecond = Double(rx - previous.receivedBytes) / elapsed
                }
                if updated.liveUploadBytesPerSecond == nil, tx >= previous.sentBytes {
                    updated.liveUploadBytesPerSecond = Double(tx - previous.sentBytes) / elapsed
                }
            }
            if let rx, let tx {
                previousUniFiClientCounters[key] = (receivedBytes: rx, sentBytes: tx, date: now)
            }
            return updated
        }
        enriched.topClients.sort {
            (($0.liveDownloadBytesPerSecond ?? 0) + ($0.liveUploadBytesPerSecond ?? 0) + Double(($0.receivedBytes ?? 0) + ($0.sentBytes ?? 0)) / 1_000_000) >
            (($1.liveDownloadBytesPerSecond ?? 0) + ($1.liveUploadBytesPerSecond ?? 0) + Double(($1.receivedBytes ?? 0) + ($1.sentBytes ?? 0)) / 1_000_000)
        }
        return enriched
    }

    private func evaluateRouterAlerts(sample: UniFiSample) {
        let wanIsOnline = routerWANIsOnline(sample.wanStatus)
        if wanIsOnline {
            routerInternetAlertArmed = true
        } else if routerInternetAlertArmed {
            routerInternetAlertArmed = false
            let message = "Router internet problem: WAN \(sample.wanStatus)"
            recordEvent(.outage, message, source: .unifi)
            logger.logOutage("ROUTER STARTED: \(message)")
            logger.logError(message)
            sendAlert(title: "Router internet lost", body: message, enabled: alertOnRouterInternetLoss)
            if discordOnRouterInternetLoss {
                sendDiscordWebhook(
                    title: "Router internet lost",
                    body: "\(message)\nWAN: \(sample.wanStatus)",
                    source: .unifi,
                    color: 0xEF4444
                )
            }
        }

        if let latency = sample.latencyMilliseconds, latency >= routerHighPingThreshold {
            if routerHighPingAlertArmed {
                routerHighPingAlertArmed = false
                let message = "Router high ping: \(Int(latency.rounded())) ms"
                recordEvent(.error, message, source: .unifi)
                logger.logError(message)
                sendAlert(title: "Router high ping detected", body: message, enabled: alertOnRouterHighPing)
                if discordOnRouterHighPing, isOnline, wanIsOnline {
                    sendDiscordWebhook(
                        title: "Router high ping",
                        body: "\(message)\nWAN: \(sample.wanStatus)",
                        source: .unifi,
                        color: 0xF59E0B
                    )
                }
            }
        } else if let latency = sample.latencyMilliseconds, latency < routerHighPingThreshold * 0.75 {
            routerHighPingAlertArmed = true
        }

        let hasZeroThroughput = sample.downloadBytesPerSecond <= 0 && sample.uploadBytesPerSecond <= 0
        if hasZeroThroughput {
            if routerZeroThroughputStartedAt == nil {
                routerZeroThroughputStartedAt = sample.date
            }
            let duration = sample.date.timeIntervalSince(routerZeroThroughputStartedAt ?? sample.date)
            if duration >= routerZeroThroughputSeconds, routerZeroThroughputAlertArmed {
                routerZeroThroughputAlertArmed = false
                let message = "Router throughput is 0.0 Mbps down/up for \(formatDuration(duration))"
                recordEvent(.error, message, source: .unifi)
                logger.logError(message)
                sendAlert(title: "Router zero throughput", body: message, enabled: alertOnRouterZeroThroughput)
                if discordOnRouterZeroThroughput {
                    sendDiscordWebhook(
                        title: "Router zero throughput",
                        body: message,
                        source: .unifi,
                        color: 0xF97316
                    )
                }
            }
        } else {
            routerZeroThroughputStartedAt = nil
            routerZeroThroughputAlertArmed = true
        }
    }

    private func routerWANIsOnline(_ status: String) -> Bool {
        let value = status.lowercased()
        if value.contains("down") || value.contains("disconnect") || value.contains("offline") || value.contains("fail") || value.contains("inactive") {
            return false
        }
        return true
    }

    func refreshResolvedAddresses() {
        let pingHost = pingHost
        let speedHost = speedTestHostDisplayText

        Task { [weak self] in
            async let pingAddresses = HostResolver.resolve(host: pingHost)
            async let speedAddresses = HostResolver.resolve(host: speedHost)
            let resolved = await (pingAddresses, speedAddresses)
            await MainActor.run {
                self?.pingResolvedAddresses = resolved.0
                self?.speedTestResolvedAddresses = resolved.1
            }
        }
    }

    func addSelectedPingPreset() {
        guard let preset = pingServerPresets.first(where: { $0.value == selectedPingPresetValue }) else { return }
        addPingTarget(name: preset.name, host: preset.value)
    }

    func addCustomPingTarget() {
        let host = customPingTargetInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else { return }
        addPingTarget(name: host, host: host)
        customPingTargetInput = ""
    }

    func addPingTarget(name: String, host: String) {
        let normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedHost.isEmpty else { return }
        if pingTargets.contains(where: { $0.host.caseInsensitiveCompare(normalizedHost) == .orderedSame }) {
            return
        }
        pingTargets.append(PingTargetStatus(name: name, host: normalizedHost))
        recordEvent(.info, "Ping server added: \(normalizedHost)")
    }

    func setPrimaryPingTarget(_ id: UUID) {
        guard let target = pingTargets.first(where: { $0.id == id }) else { return }
        pingHost = target.host
        tracerouteTarget = target.host
        refreshResolvedAddresses()
        recordEvent(.info, "Primary ping target set to \(target.host)")
    }

    func removePingTarget(_ id: UUID) {
        guard let target = pingTargets.first(where: { $0.id == id }), target.host != pingHost else { return }
        pingTargets.removeAll { $0.id == id }
        recordEvent(.info, "Ping server removed: \(target.host)")
    }

    func useSelectedSpeedPreset() {
        guard let preset = speedServerPresets.first(where: { $0.value == selectedSpeedPresetValue }),
              let url = URL(string: preset.value) else {
            return
        }
        setSpeedTestURL(url, label: preset.name)
    }

    func useCustomSpeedTestURL() {
        let value = customSpeedTestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value), url.scheme != nil, url.host() != nil else {
            speedTestErrorText = "Enter a valid http or https URL"
            return
        }
        setSpeedTestURL(url, label: "Custom")
    }

    func useSelectedUploadPreset() {
        guard let preset = uploadServerPresets.first(where: { $0.value == selectedUploadPresetValue }),
              let url = URL(string: preset.value) else {
            return
        }
        setUploadTestURL(url, label: preset.name)
    }

    func useCustomUploadTestURL() {
        let value = customUploadTestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value), url.scheme != nil, url.host() != nil else {
            speedTestErrorText = "Enter a valid upload http or https URL"
            return
        }
        setUploadTestURL(url, label: "Custom")
    }

    func setSpeedTestURL(_ url: URL, label: String) {
        if fullSpeedModeEnabled {
            fullDownloadLoad.stop()
            fullDownloadLoad.start(
                sourceURLs: downloadLoadURLs(selectedURL: url),
                direction: .download,
                connections: continuousDownloadConnections,
                segmentDuration: continuousDownloadSegmentDuration,
                rateLimitBytesPerSecond: nil
            )
        }
        speedTestURLString = url.absoluteString
        customSpeedTestURLInput = url.absoluteString
        speedTestResolvedAddresses = []
        refreshLowMonitorLoads()
        refreshResolvedAddresses()
        recordEvent(.info, "Speed test server set to \(label): \(url.absoluteString)")
    }

    func setUploadTestURL(_ url: URL, label: String) {
        if fullUploadModeEnabled {
            fullUploadLoad.stop()
            fullUploadLoad.start(
                sourceURLs: [url],
                direction: .upload,
                connections: continuousUploadConnections,
                segmentDuration: continuousUploadSegmentDuration,
                rateLimitBytesPerSecond: nil
            )
        }
        uploadTestURLString = url.absoluteString
        customUploadTestURLInput = url.absoluteString
        refreshLowMonitorLoads()
        recordEvent(.info, "Upload test server set to \(label): \(url.absoluteString)")
    }

    func setFullSpeedMode(_ enabled: Bool) {
        guard fullSpeedModeEnabled != enabled else { return }
        fullSpeedModeEnabled = enabled
        if enabled {
            startFullDownloadLoad(resetCounters: true)
            lastStatusLine = "Full download load active"
            recordEvent(.info, "Full download load enabled")
        } else {
            fullDownloadLoad.stop()
            fullLoadStartedAt = nil
            fullLoadStoppedAt = Date()
            fullLoadStartReceivedBytes = nil
            lastStatusLine = "Low monitor active"
            refreshLowMonitorLoads()
            recordEvent(.info, "Full download load stopped")
        }
    }

    func setFullUploadMode(_ enabled: Bool) {
        guard fullUploadModeEnabled != enabled else { return }
        fullUploadModeEnabled = enabled
        if enabled {
            startFullUploadLoad(resetCounters: true)
            lastStatusLine = "Full upload load active"
            recordEvent(.info, "Full upload load enabled")
        } else {
            fullUploadLoad.stop()
            fullUploadStartedAt = nil
            fullUploadStoppedAt = Date()
            fullUploadStartSentBytes = nil
            lastStatusLine = "Low monitor active"
            refreshLowMonitorLoads()
            recordEvent(.info, "Full upload load stopped")
        }
    }

    private func startFullDownloadLoad(resetCounters: Bool) {
        let counters = readInterfaceCounters()
        if resetCounters {
            fullLoadDownloadedBytes = 0
            fullLoadStartedAt = Date()
        }
        fullLoadStartReceivedBytes = counters.receivedBytes >= fullLoadDownloadedBytes ? counters.receivedBytes - fullLoadDownloadedBytes : counters.receivedBytes
        fullLoadStoppedAt = nil
        fullDownloadLoad.start(
            sourceURLs: downloadLoadURLs(selectedURL: speedTestURL),
            direction: .download,
            connections: continuousDownloadConnections,
            segmentDuration: continuousDownloadSegmentDuration,
            rateLimitBytesPerSecond: nil
        )
        refreshLowMonitorLoads()
    }

    private func startFullUploadLoad(resetCounters: Bool) {
        let counters = readInterfaceCounters()
        if resetCounters {
            fullUploadTransferredBytes = 0
            fullUploadStartedAt = Date()
        }
        fullUploadStartSentBytes = counters.sentBytes >= fullUploadTransferredBytes ? counters.sentBytes - fullUploadTransferredBytes : counters.sentBytes
        fullUploadStoppedAt = nil
        fullUploadLoad.start(
            sourceURLs: [uploadTestURL],
            direction: .upload,
            connections: continuousUploadConnections,
            segmentDuration: continuousUploadSegmentDuration,
            rateLimitBytesPerSecond: nil
        )
        refreshLowMonitorLoads()
    }

    func usePingTargetForTraceroute() {
        tracerouteTarget = pingHost
    }

    func runTraceroute() {
        guard !tracerouteInProgress else { return }
        let target = cleanTracerouteTarget()
        tracerouteTarget = target
        tracerouteInProgress = true
        tracerouteErrorText = nil
        tracerouteOutput = "Starting traceroute to \(target)..."
        lastStatusLine = "Running traceroute to \(target)"
        recordEvent(.info, "Traceroute started: \(target)")

        Task { [weak self] in
            let result = await TracerouteRunner.run(host: target)
            await MainActor.run {
                self?.handleTracerouteResult(result)
            }
        }
    }

    func runFullSpeedTestNow() {
        runBenchmark(direction: .download)
    }

    func runUploadBenchmarkNow() {
        runBenchmark(direction: .upload)
    }

    private func runBenchmark(direction: TransferDirection) {
        guard !speedTestInProgress else { return }
        speedTestInProgress = true
        speedTestProgress = 0
        speedTestErrorText = nil
        currentBenchmarkDirection = direction
        speedTestStartedAt = Date()
        lastStatusLine = "Running \(direction.label.lowercased()) benchmark"
        startSpeedTestProgressTimer()
        recordEvent(.info, "\(direction.label) benchmark started")
        let selectedURL = direction == .download ? speedTestURL : uploadTestURL
        let streams = max(1, min(benchmarkStreamCount, maximumBenchmarkStreams))
        let restoreDownload = fullSpeedModeEnabled
        let restoreUpload = fullUploadModeEnabled
        if restoreDownload {
            fullDownloadLoad.stop()
        }
        if restoreUpload {
            fullUploadLoad.stop()
        }
        lowMonitorDownloadLoad.stop()
        lowMonitorUploadLoad.stop()

        Task { [weak self] in
            let result = await SpeedTestRunner.run(
                sourceURL: selectedURL,
                sourceURLs: direction == .download ? Self.downloadLoadURLs(selectedURL: selectedURL) : [selectedURL],
                direction: direction,
                duration: fullSpeedTestDuration,
                connections: streams
            )
            await MainActor.run {
                self?.handleSpeedTestResult(result, restoreDownload: restoreDownload, restoreUpload: restoreUpload)
            }
        }
    }

    func openLogFolder() {
        NSWorkspace.shared.open(logFolder)
    }

    func refreshLogViewer() {
        do {
            logViewerText = try logger.readLog(named: selectedLogName, maxBytes: 90_000)
            logViewerErrorText = nil
            logViewerLoadedAt = Date()
        } catch {
            logViewerText = ""
            logViewerErrorText = error.localizedDescription
            logViewerLoadedAt = Date()
        }
    }

    private func parseLogLine(_ line: String) -> LogViewerItem {
        var timestamp = ""
        var message = line
        if line.hasPrefix("["),
           let close = line.firstIndex(of: "]") {
            timestamp = String(line[line.index(after: line.startIndex)..<close])
            message = String(line[line.index(after: close)...]).trimmingCharacters(in: .whitespaces)
        }

        let lower = message.lowercased()
        let readable = readableLogMessage(message)
        let kind: String
        let color: Color
        let icon: String
        if lower.contains("error") || lower.contains("failed") || lower.contains("timeout") {
            kind = "Issue"
            color = .orange
            icon = "exclamationmark.triangle"
        } else if lower.contains("outage") || lower.contains("offline") {
            kind = "Outage"
            color = .red
            icon = "wifi.exclamationmark"
        } else if lower.contains("router_speedtest") || lower.contains("benchmark") || lower.contains("speed") {
            kind = "Speed"
            color = .purple
            icon = "speedometer"
        } else if lower.contains("router_sample") || lower.contains("sample") {
            kind = "Sample"
            color = .blue
            icon = "waveform.path"
        } else if lower.contains("ping") {
            kind = "Ping"
            color = .green
            icon = "dot.radiowaves.left.and.right"
        } else {
            kind = "Event"
            color = .secondary
            icon = "doc.text"
        }

        return LogViewerItem(
            timestamp: timestamp.isEmpty ? "No timestamp" : timestamp,
            timeBucket: logTimeBucket(timestamp),
            source: readable.source,
            kind: kind,
            title: readable.title,
            detail: readable.detail,
            message: message,
            rawMessage: message,
            color: color,
            icon: icon
        )
    }

    private func readableLogMessage(_ message: String) -> (source: String, title: String, detail: String) {
        let lower = message.lowercased()
        let fields = logFields(from: message)
        let source = fields["source"] ?? (lower.contains("router") || lower.contains("unifi") ? "UniFi" : "Mac")

        if lower.hasPrefix("sample ") {
            let ping = fields["ping_ms"].map { $0 == "timeout" ? "timeout" : "\($0) ms" } ?? "n/a"
            let down = fields["download_bps"].flatMap(Double.init).map(formatMbps) ?? "n/a"
            let up = fields["upload_bps"].flatMap(Double.init).map(formatMbps) ?? "n/a"
            return ("Mac", "Mac sample", "Ping \(ping), down \(down), up \(up), host \(fields["host"] ?? "n/a")")
        }

        if lower.hasPrefix("router_sample ") {
            let down = fields["down_bps"].flatMap(Double.init).map(formatMbps) ?? "n/a"
            let up = fields["up_bps"].flatMap(Double.init).map(formatMbps) ?? "n/a"
            let latency = fields["latency_ms"].map { $0 == "n/a" ? "n/a" : "\($0) ms" } ?? "n/a"
            return ("UniFi", "Router sample", "WAN \(fields["wan"] ?? "n/a"), latency \(latency), down \(down), up \(up)")
        }

        if lower.hasPrefix("ping_targets ") {
            let values = message.replacingOccurrences(of: "ping_targets", with: "").trimmingCharacters(in: .whitespaces)
            return ("Mac", "Ping target sweep", values.isEmpty ? "No target details" : values)
        }

        if lower.hasPrefix("router_speedtest ") {
            let down = fields["down_mbps"].map { "\($0) Mbps down" } ?? "down n/a"
            let up = fields["up_mbps"].map { "\($0) Mbps up" } ?? "up n/a"
            let latency = fields["latency_ms"].map { ", \($0) ms" } ?? ""
            return ("UniFi", "Router speed test", "\(down), \(up)\(latency)")
        }

        if lower.hasPrefix("benchmark ") {
            let direction = fields["direction"]?.capitalized ?? "Benchmark"
            let speed = fields["mbps"].map { "\($0) Mbps" } ?? "n/a"
            return ("Mac", "\(direction) benchmark", "\(speed), \(fields["bytes"] ?? "0") bytes, \(fields["duration"] ?? "n/a")s")
        }

        if lower.hasPrefix("event ") {
            let eventSource = fields["source"] ?? source
            let title = fields["kind"]?.capitalized ?? "Event"
            return (eventSource, title, fields["message"] ?? message)
        }

        if lower.hasPrefix("outage ") {
            return (source, "Outage", message.replacingOccurrences(of: "outage", with: "").trimmingCharacters(in: .whitespaces))
        }

        if lower.hasPrefix("error ") {
            return (source, "Issue", message.replacingOccurrences(of: "error", with: "").trimmingCharacters(in: .whitespaces))
        }

        if lower.hasPrefix("router_client_test ") {
            let ping = fields["ping_ms"].map { "\($0) ms" } ?? "n/a"
            let transfer = fields["transfer_mbps"].map { "\($0) Mbps" } ?? "n/a"
            return ("UniFi", "Router to Mac test", "Ping \(ping), transfer \(transfer), host \(fields["host"] ?? "n/a")")
        }

        if lower.hasPrefix("router_diagnostic ") {
            return ("UniFi", "Router diagnostic", "\(fields["command"] ?? "diagnostic") to \(fields["target"] ?? "n/a")")
        }

        if lower.hasPrefix("traceroute ") {
            return ("Mac", "Traceroute", "Target \(fields["target"] ?? "n/a"), exit \(fields["exit_code"] ?? "n/a")")
        }

        return (source, fallbackTitle(for: message), message)
    }

    private func logFields(from message: String) -> [String: String] {
        var fields: [String: String] = [:]
        guard let regex = try? NSRegularExpression(pattern: #"([A-Za-z0-9_]+)=("[^"]*"|\S+)"#) else {
            return fields
        }
        let nsRange = NSRange(message.startIndex..<message.endIndex, in: message)
        for match in regex.matches(in: message, range: nsRange) {
            guard match.numberOfRanges == 3,
                  let keyRange = Range(match.range(at: 1), in: message),
                  let valueRange = Range(match.range(at: 2), in: message) else {
                continue
            }
            let key = String(message[keyRange])
            var value = String(message[valueRange])
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value.removeFirst()
                value.removeLast()
            }
            fields[key] = value
        }
        return fields
    }

    private func logTimeBucket(_ timestamp: String) -> String {
        guard timestamp.count >= 16 else { return timestamp }
        return String(timestamp.prefix(16)).replacingOccurrences(of: "T", with: " ")
    }

    private func fallbackTitle(for message: String) -> String {
        let first = message.split(separator: " ", maxSplits: 1).first.map(String.init) ?? "Event"
        return first.replacingOccurrences(of: "_", with: " ").capitalized
    }

    func resetOutageState() {
        if isOnline {
            pendingOutageStartedAt = nil
            return
        }
        outageStartedAt = nil
        pendingOutageStartedAt = nil
        isOnline = true
        lastStatusLine = "Alert cleared manually"
        recordEvent(.info, "Manual alert clear")
    }

    func testAlertSound() {
        guard alertSoundsEnabled else { return }
        playAlertSound()
    }

    func testDiscordWebhook() {
        sendDiscordWebhook(
            title: "Network Watch test",
            body: "Discord webhook is connected.",
            source: .mac,
            color: 0x3B82F6,
            updateStatus: true
        )
    }

    private func sample() {
        let now = Date()
        refreshMacInterfaceInfoIfNeeded(now: now)
        processUniFiReconnectIfNeeded(now: now)
        if unifiConnected, !unifiConnecting, !unifiSpeedTestInProgress {
            let age = lastUniFiRefreshAt.map { now.timeIntervalSince($0) } ?? unifiAutoRefreshInterval
            if age >= unifiAutoRefreshInterval {
                lastUniFiRefreshAt = now
                refreshUniFiStatus(recordEvent: false)
            }
        }
        let counters = readInterfaceCounters()
        let speed = calculateSpeed(from: counters, now: now)
        updateFullLoadCounters(counters)
        previousCounters = counters

        let targetSnapshot = verificationPingTargets()
        let routerPingHost = routerLocalPingHost()

        Task { [weak self, primaryHost = pingHost, routerPingHost] in
            let results = await withTaskGroup(of: PingTargetProbe.self, returning: [PingTargetProbe].self) { group in
                for target in targetSnapshot {
                    group.addTask {
                        let result = await PingRunner.ping(host: target.host)
                        return PingTargetProbe(targetID: target.id, host: target.host, result: result)
                    }
                }

                var probes: [PingTargetProbe] = []
                for await probe in group {
                    probes.append(probe)
                }
                return probes
            }
            let routerPing: PingResult?
            if let routerPingHost {
                routerPing = await PingRunner.ping(host: routerPingHost)
            } else {
                routerPing = nil
            }
            await MainActor.run {
                if routerPingHost != nil {
                    self?.localRouterPingMilliseconds = routerPing?.milliseconds
                    self?.recordLocalRouterPingSample(routerPing?.milliseconds)
                }
                self?.handlePingResults(results, primaryHost: primaryHost, speed: speed)
            }
        }
    }

    private func recordLocalRouterPingSample(_ milliseconds: Double?) {
        guard unifiConnected else { return }
        if let last = unifiSamples.last, Date().timeIntervalSince(last.date) < 0.75, last.latencyMilliseconds != nil {
            return
        }
        let sample = UniFiSample(
            date: Date(),
            downloadBytesPerSecond: unifiSnapshot.liveDownloadBytesPerSecond ?? 0,
            uploadBytesPerSecond: unifiSnapshot.liveUploadBytesPerSecond ?? 0,
            latencyMilliseconds: milliseconds,
            clientCount: unifiSnapshot.clientCount,
            wanStatus: unifiSnapshot.wanStatus
        )
        unifiSamples.append(sample)
        if unifiSamples.count > 1200 {
            unifiSamples.removeFirst(unifiSamples.count - 1200)
        }
    }

    private func routerLocalPingHost() -> String? {
        if let host = macInterfaceInfo.routerAddress, !host.isEmpty {
            return host
        }
        if let host = unifiSnapshot.gatewayIPAddress, !host.isEmpty {
            return host
        }
        if let host = normalizeUniFiBaseURL(unifiConsoleURLInput)?.host(), !host.isEmpty, isPrivateRouterAddress(host) {
            return host
        }
        return unifiConnected ? "192.168.1.1" : nil
    }

    private func isPrivateRouterAddress(_ host: String) -> Bool {
        host.hasPrefix("192.168.") || host.hasPrefix("10.") || host.range(of: #"^172\.(1[6-9]|2[0-9]|3[0-1])\."#, options: .regularExpression) != nil
    }

    private func refreshMacInterfaceInfoIfNeeded(now: Date) {
        if let lastMacInterfaceRefreshAt, now.timeIntervalSince(lastMacInterfaceRefreshAt) < macInterfaceRefreshInterval {
            return
        }
        lastMacInterfaceRefreshAt = now
        Task { [weak self] in
            let info = await MacInterfaceReader.current()
            await MainActor.run {
                self?.macInterfaceInfo = info
            }
        }
    }

    private func verificationPingTargets() -> [PingTargetStatus] {
        var targets = pingTargets.isEmpty ? [PingTargetStatus(name: pingHost, host: pingHost)] : pingTargets
        for preset in pingServerPresets.prefix(3) where !targets.contains(where: { $0.host.caseInsensitiveCompare(preset.value) == .orderedSame }) {
            targets.append(PingTargetStatus(name: preset.name, host: preset.value))
        }
        if !targets.contains(where: { $0.host.caseInsensitiveCompare(pingHost) == .orderedSame }) {
            targets.insert(PingTargetStatus(name: pingHost, host: pingHost), at: 0)
        }
        return targets
    }

    private func handlePingResults(_ results: [PingTargetProbe], primaryHost: String, speed: (download: Double, upload: Double)) {
        for probe in results {
            updatePingTarget(with: probe)
        }

        let primaryProbe = results.first {
            $0.host.caseInsensitiveCompare(primaryHost) == .orderedSame
        } ?? results.first

        guard let primaryProbe else { return }
        let verificationProbe = results.first { $0.result.isOnline }
        handlePing(
            primaryProbe.result,
            speed: speed,
            internetOnline: verificationProbe != nil,
            verificationHost: verificationProbe?.host,
            checkedHostCount: results.count
        )
        logger.logPingTargets(results)
    }

    private func updatePingTarget(with probe: PingTargetProbe) {
        guard let index = pingTargets.firstIndex(where: { $0.id == probe.targetID || $0.host.caseInsensitiveCompare(probe.host) == .orderedSame }) else {
            return
        }
        pingTargets[index].lastPingMilliseconds = probe.result.milliseconds
        pingTargets[index].remoteAddress = probe.result.remoteAddress
        pingTargets[index].lastUpdatedAt = Date()
        pingTargets[index].online = probe.result.isOnline
        pingTargets[index].attempts += 1
        if !probe.result.isOnline {
            pingTargets[index].failures += 1
        }
    }

    private func updateFullLoadCounters(_ counters: InterfaceCounters) {
        if fullSpeedModeEnabled, let fullLoadStartReceivedBytes, counters.receivedBytes >= fullLoadStartReceivedBytes {
            fullLoadDownloadedBytes = counters.receivedBytes - fullLoadStartReceivedBytes
        }
        if fullUploadModeEnabled, let fullUploadStartSentBytes, counters.sentBytes >= fullUploadStartSentBytes {
            fullUploadTransferredBytes = counters.sentBytes - fullUploadStartSentBytes
        }
    }

    private func startSpeedTestProgressTimer() {
        speedTestProgressTimer?.invalidate()
        speedTestProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let speedTestStartedAt = self.speedTestStartedAt else { return }
                let elapsed = Date().timeIntervalSince(speedTestStartedAt)
                self.speedTestProgress = min(elapsed / fullSpeedTestDuration, 0.98)
            }
        }
    }

    private func handleSpeedTestResult(_ result: SpeedTestResult, restoreDownload: Bool, restoreUpload: Bool) {
        speedTestProgressTimer?.invalidate()
        speedTestProgressTimer = nil
        speedTestStartedAt = nil
        speedTestInProgress = false
        currentBenchmarkDirection = nil
        speedTestProgress = 1
        lastSpeedTestRunAt = result.date
        logger.logSpeedTest(result)
        if !result.remoteAddresses.isEmpty {
            speedTestResolvedAddresses = result.remoteAddresses
        }

        if let errorMessage = result.errorMessage {
            speedTestErrorText = errorMessage
            lastStatusLine = "Full speed test failed"
            recordEvent(.error, "Full speed test failed: \(errorMessage)")
            logger.logError("Full speed test failed: \(errorMessage)")
            sendAlert(title: "Speed test failed", body: errorMessage, enabled: true)
            restoreContinuousLoads(download: restoreDownload, upload: restoreUpload)
            return
        }

        lastSpeedTest = result
        let speed = formatMbps(result.bytesPerSecond)
        lastStatusLine = "\(result.direction.label) benchmark complete: \(speed)"
        recordEvent(.info, "\(result.direction.label) benchmark: \(speed)")
        restoreContinuousLoads(download: restoreDownload, upload: restoreUpload)
    }

    private func restoreContinuousLoads(download: Bool, upload: Bool) {
        if download, fullSpeedModeEnabled {
            startFullDownloadLoad(resetCounters: false)
        }
        if upload, fullUploadModeEnabled {
            startFullUploadLoad(resetCounters: false)
        }
        refreshLowMonitorLoads()
    }

    private func refreshLowMonitorLoads() {
        if fullSpeedModeEnabled {
            lowMonitorDownloadLoad.stop()
        } else {
            lowMonitorDownloadLoad.start(
                sourceURLs: [speedTestURL],
                direction: .download,
                connections: lowMonitorDownloadConnections,
                segmentDuration: continuousDownloadSegmentDuration,
                rateLimitBytesPerSecond: lowMonitorBytesPerSecond
            )
        }

        if fullUploadModeEnabled {
            lowMonitorUploadLoad.stop()
        } else {
            lowMonitorUploadLoad.start(
                sourceURLs: [uploadTestURL],
                direction: .upload,
                connections: lowMonitorUploadConnections,
                segmentDuration: continuousUploadSegmentDuration,
                rateLimitBytesPerSecond: lowMonitorBytesPerSecond
            )
        }
    }

    private static func downloadLoadURLs(selectedURL: URL) -> [URL] {
        var urls = [selectedURL]
        for url in downloadTestURLs where !urls.contains(url) {
            urls.append(url)
        }
        return urls
    }

    private func downloadLoadURLs(selectedURL: URL) -> [URL] {
        Self.downloadLoadURLs(selectedURL: selectedURL)
    }

    private func handleTracerouteResult(_ result: TracerouteResult) {
        tracerouteInProgress = false
        lastTracerouteFinishedAt = result.finishedAt
        tracerouteOutput = result.output
        logger.logTraceroute(result)

        if result.succeeded {
            tracerouteErrorText = nil
            lastStatusLine = "Traceroute complete: \(result.target)"
            recordEvent(.info, "Traceroute complete: \(result.target)")
        } else {
            let message = result.errorMessage ?? "Traceroute failed for \(result.target)"
            tracerouteErrorText = message
            lastStatusLine = "Traceroute failed"
            recordEvent(.error, message)
            logger.logError(message)
            sendAlert(title: "Traceroute failed", body: message, enabled: true)
        }
    }

    private func calculateSpeed(from counters: InterfaceCounters, now: Date) -> (download: Double, upload: Double) {
        guard let previousCounters else { return (0, 0) }
        let elapsed = max(now.timeIntervalSince(previousCounters.date), 0.1)
        let download = Double(counters.receivedBytes >= previousCounters.receivedBytes ? counters.receivedBytes - previousCounters.receivedBytes : 0) / elapsed
        let upload = Double(counters.sentBytes >= previousCounters.sentBytes ? counters.sentBytes - previousCounters.sentBytes : 0) / elapsed
        return (download, upload)
    }

    private func handlePing(
        _ result: PingResult,
        speed: (download: Double, upload: Double),
        internetOnline: Bool,
        verificationHost: String?,
        checkedHostCount: Int
    ) {
        let receivedAt = Date()
        lastPingMilliseconds = result.milliseconds
        lastPingUpdatedAt = receivedAt
        if let remoteAddress = result.remoteAddress, !remoteAddress.isEmpty {
            pingResolvedAddresses = [remoteAddress]
        }
        if result.isOnline {
            internetVerificationText = "Primary target"
        } else if internetOnline, let verificationHost {
            internetVerificationText = "Primary failed; internet verified by \(verificationHost)"
        } else {
            internetVerificationText = "All \(checkedHostCount) ping targets failed"
        }
        let sample = NetworkSample(
            date: receivedAt,
            downloadBytesPerSecond: speed.download,
            uploadBytesPerSecond: speed.upload,
            pingMilliseconds: result.milliseconds,
            online: internetOnline,
            primaryOnline: result.isOnline,
            verificationHost: verificationHost,
            fullLoadActive: fullSpeedModeEnabled,
            fullUploadActive: fullUploadModeEnabled
        )
        samples.append(sample)
        if samples.count > 600 {
            samples.removeFirst(samples.count - 600)
        }

        logger.logSample(sample, host: pingHost)

        if internetOnline {
            handleOnline(date: receivedAt)
        } else {
            handleOfflineCandidate(date: receivedAt, error: result.errorMessage ?? "Ping timeout")
        }

        if let ping = result.milliseconds, ping >= highPingThreshold {
            handleHighPing(ping)
        } else if let ping = result.milliseconds, ping < highPingThreshold * 0.75 {
            highPingAlertArmed = true
        }
    }

    private func handleOnline(date: Date) {
        pendingOutageStartedAt = nil
        pendingOutageError = "Ping timeout"
        if !isOnline {
            let duration = outageStartedAt.map { date.timeIntervalSince($0) } ?? 0
            let message = "Connection restored after \(formatDuration(duration))"
            recordEvent(.outage, message)
            logger.logOutage("RESTORED after \(formatDuration(duration))")
            if discordOnMacRestored {
                sendDiscordWebhook(
                    title: "Internet restored",
                    body: "\(message)\nPing target: \(pingHost)",
                    source: .mac,
                    color: 0x22C55E
                )
            }
        }
        isOnline = true
        outageStartedAt = nil
        lastStatusLine = fullSpeedModeEnabled ? "Online - full download load active" : "Online and monitoring"
    }

    private func handleOfflineCandidate(date: Date, error: String) {
        if pendingOutageStartedAt == nil {
            pendingOutageStartedAt = date
        }
        pendingOutageError = error

        let elapsed = date.timeIntervalSince(pendingOutageStartedAt ?? date)
        guard elapsed >= defaultInternetOutageVerificationSeconds else {
            lastStatusLine = "Verifying internet problem (\(Int(elapsed.rounded()))s)"
            return
        }

        handleOffline(date: pendingOutageStartedAt ?? date, error: pendingOutageError)
    }

    private func handleOffline(date: Date, error: String) {
        lastStatusLine = "Network problem detected"
        if isOnline {
            isOnline = false
            outageStartedAt = date
            pendingOutageStartedAt = nil
            outageCount += 1
            let message = "Internet drop detected: \(error)"
            recordEvent(.outage, message)
            logger.logOutage("STARTED: \(message)")
            logger.logError(message)
            sendAlert(title: "Network Watch", body: message, enabled: alertOnOutage)
            if discordOnMacOutage {
                sendDiscordWebhook(
                    title: "Internet outage detected",
                    body: "\(message)\nPing target: \(pingHost)",
                    source: .mac,
                    color: 0xEF4444
                )
            }
        } else {
            logger.logError("Still offline: \(error)")
        }
    }

    private func handleHighPing(_ ping: Double) {
        guard highPingAlertArmed else { return }
        highPingAlertArmed = false
        let message = "High ping: \(Int(ping.rounded())) ms to \(pingHost)"
        recordEvent(.error, message)
        logger.logError(message)
        sendAlert(title: "High ping detected", body: message, enabled: alertOnHighPing)
        if discordOnMacHighPing, isOnline {
            sendDiscordWebhook(
                title: "Mac high ping",
                body: message,
                source: .mac,
                color: 0xF59E0B
            )
        }
    }

    private func sendAlert(title: String, body: String, enabled: Bool) {
        guard enabled else { return }
        if alertSoundsEnabled {
            playAlertSound()
        }
        NotificationManager.shared.alert(title: title, body: body, sound: alertSoundsEnabled)
    }

    private func sendDiscordWebhook(title: String, body: String, source: NetworkEvent.Source, color: Int, updateStatus: Bool = false) {
        let trimmed = discordWebhookURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let url = URL(string: trimmed), url.scheme?.hasPrefix("http") == true else {
            if updateStatus {
                discordWebhookStatusText = "Enter a valid Discord webhook URL"
            }
            return
        }

        if updateStatus {
            discordWebhookStatusText = "Sending Discord test..."
        }

        let payload: [String: Any] = [
            "username": "Network Watch",
            "embeds": [
                [
                    "title": title,
                    "description": body,
                    "color": color,
                    "timestamp": ISO8601DateFormatter().string(from: Date()),
                    "footer": [
                        "text": "\(source.label) event"
                    ]
                ]
            ]
        ]

        Task { [weak self] in
            do {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try JSONSerialization.data(withJSONObject: payload)
                let (_, response) = try await URLSession.shared.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                await MainActor.run {
                    if (200...299).contains(code) {
                        if updateStatus {
                            self?.discordWebhookStatusText = "Discord webhook sent successfully"
                        }
                    } else {
                        self?.discordWebhookStatusText = "Discord webhook failed with HTTP \(code)"
                        self?.logger.logError("Discord webhook failed with HTTP \(code)")
                    }
                }
            } catch {
                await MainActor.run {
                    self?.discordWebhookStatusText = "Discord webhook failed: \(error.localizedDescription)"
                    self?.logger.logError("Discord webhook failed: \(error.localizedDescription)")
                }
            }
        }
    }

    private func playAlertSound() {
        if NSSound(named: NSSound.Name("Funk"))?.play() != true {
            NSSound.beep()
        }
    }

    private func recordEvent(_ kind: NetworkEvent.Kind, _ message: String, source: NetworkEvent.Source = .mac) {
        let event = NetworkEvent(date: Date(), kind: kind, source: source, message: message)
        events.insert(event, at: 0)
        if events.count > 2000 {
            events.removeLast(events.count - 2000)
        }
        logger.logEvent(kind: kind, source: source, message: message)
    }

    private func formatMbps(_ bytesPerSecond: Double) -> String {
        String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }

    private func formatOptionalMbps(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond else { return "n/a" }
        return formatMbps(bytesPerSecond)
    }

    private func formatOptionalData(_ bytes: UInt64?) -> String {
        guard let bytes else { return "n/a" }
        return formatData(bytes)
    }

    private func formatOptionalPercent(_ value: Double?) -> String {
        guard let value else { return "n/a" }
        return String(format: "%.0f%%", value)
    }

    private func formatData(_ bytes: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        if index == 0 {
            return "\(Int(value)) \(units[index])"
        }
        return String(format: "%.1f %@", value, units[index])
    }

    private func formatMilliseconds(_ milliseconds: Double) -> String {
        if milliseconds < 100 {
            return String(format: "%.1f ms", milliseconds)
        }
        return "\(Int(milliseconds.rounded())) ms"
    }

    private func recentPingValues(limit: Int) -> [Double] {
        samples.suffix(limit).compactMap(\.pingMilliseconds)
    }

    private func cleanTracerouteTarget() -> String {
        let target = tracerouteTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        return target.isEmpty ? pingHost : target
    }

    private func cleanUniFiSite() -> String {
        let site = unifiSiteInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return site.isEmpty ? "default" : site
    }

    private func normalizeUniFiBaseURL(_ value: String) -> URL? {
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return nil
        }
        if !trimmed.contains("://") {
            trimmed = "https://\(trimmed)"
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard let url = URL(string: trimmed), url.scheme != nil, url.host() != nil else {
            return nil
        }
        return url
    }

    private func formatDuration(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded())
        if seconds < 60 {
            return "\(seconds)s"
        }
        return "\(seconds / 60)m \(seconds % 60)s"
    }
}

enum RecentEventsFilter: String, CaseIterable, Identifiable {
    case all
    case mac
    case unifi

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "All"
        case .mac: "Mac"
        case .unifi: "UniFi"
        }
    }
}

enum LogViewerMode: String, CaseIterable, Identifiable {
    case timeline
    case summary
    case raw

    var id: String { rawValue }

    var label: String {
        switch self {
        case .timeline: "Timeline"
        case .summary: "Summary"
        case .raw: "Raw"
        }
    }
}

struct MacInterfaceInfo {
    var interfaceName: String?
    var serviceName: String?
    var connectionType: String
    var ssid: String?
    var bandText: String?
    var channelText: String?
    var authType: String?
    var phyMode: String?
    var bssid: String?
    var rssi: Int?
    var noise: Int?
    var linkSpeedMbps: Int?
    var ipv4Address: String?
    var routerAddress: String?
    var subnetMask: String?
    var macAddress: String?
    var detailParts: [String]
    var updatedAt = Date()

    static let unknown = MacInterfaceInfo(
        interfaceName: nil,
        serviceName: nil,
        connectionType: "Unknown",
        ssid: nil,
        bandText: nil,
        channelText: nil,
        authType: nil,
        phyMode: nil,
        bssid: nil,
        rssi: nil,
        noise: nil,
        linkSpeedMbps: nil,
        ipv4Address: nil,
        routerAddress: nil,
        subnetMask: nil,
        macAddress: nil,
        detailParts: ["Detecting active interface"]
    )

    var summary: String {
        if connectionType == "Wi-Fi", let ssid, !ssid.isEmpty {
            return "Wi-Fi \(ssid)"
        }
        return connectionType
    }

    var detail: String {
        let values = detailParts.filter { !$0.isEmpty }
        return values.isEmpty ? "Connection details unavailable" : values.joined(separator: " - ")
    }

    var typeText: String {
        connectionType
    }

    var linkSpeedText: String {
        guard let linkSpeedMbps else { return "n/a" }
        return "\(linkSpeedMbps) Mbps"
    }

    var icon: String {
        connectionType == "Wi-Fi" ? "wifi" : "cable.connector"
    }
}

enum MacInterfaceReader {
    static func current() async -> MacInterfaceInfo {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: currentSync())
            }
        }
    }

    private static func currentSync() -> MacInterfaceInfo {
        let hardwarePorts = parseHardwarePorts(run("/usr/sbin/networksetup", ["-listallhardwareports"]))
        let wifiDevice = hardwarePorts.first { $0.port.lowercased().contains("wi-fi") || $0.port.lowercased().contains("airport") }?.device
        let routeInterface = parseDefaultInterface(run("/sbin/route", ["-n", "get", "default"]))
        let interfaceName = routeInterface ?? activeServiceDevice(from: hardwarePorts)
        let serviceName = hardwarePorts.first { $0.device == interfaceName }?.port
        let type = connectionType(serviceName: serviceName, interfaceName: interfaceName, wifiDevice: wifiDevice)
        let network = networkDetails(interface: interfaceName, serviceName: serviceName)

        if type == "Wi-Fi", let device = interfaceName ?? wifiDevice {
            let wifi = wifiDetails(device: device)
            var parts: [String] = []
            if let serviceName { parts.append(serviceName) }
            if let band = wifi.bandText { parts.append(band) }
            if let auth = wifi.authType { parts.append(auth) }
            if let speed = wifi.linkSpeedMbps { parts.append("\(speed) Mbps") }
            if let interfaceName { parts.append(interfaceName) }
            return MacInterfaceInfo(
                interfaceName: interfaceName,
                serviceName: serviceName,
                connectionType: "Wi-Fi",
                ssid: wifi.ssid,
                bandText: wifi.bandText,
                channelText: wifi.channelText,
                authType: wifi.authType,
                phyMode: wifi.phyMode,
                bssid: wifi.bssid,
                rssi: wifi.rssi,
                noise: wifi.noise,
                linkSpeedMbps: wifi.linkSpeedMbps,
                ipv4Address: network.ipv4,
                routerAddress: network.router,
                subnetMask: network.subnet,
                macAddress: network.mac,
                detailParts: parts
            )
        }

        let speed = interfaceName.flatMap { ethernetSpeedMbps(interface: $0) }
        var parts: [String] = []
        if let serviceName { parts.append(serviceName) }
        if let speed { parts.append("\(speed) Mbps") }
        if let interfaceName { parts.append(interfaceName) }
        return MacInterfaceInfo(
            interfaceName: interfaceName,
            serviceName: serviceName,
            connectionType: type,
            ssid: nil,
            bandText: nil,
            channelText: nil,
            authType: nil,
            phyMode: nil,
            bssid: nil,
            rssi: nil,
            noise: nil,
            linkSpeedMbps: speed,
            ipv4Address: network.ipv4,
            routerAddress: network.router,
            subnetMask: network.subnet,
            macAddress: network.mac,
            detailParts: parts
        )
    }

    private static func activeServiceDevice(from ports: [(port: String, device: String)]) -> String? {
        for candidate in ports {
            let text = run("/usr/sbin/networksetup", ["-getinfo", candidate.port])
            if text.contains("IP address:") && !text.contains("IP address: none") {
                return candidate.device
            }
        }
        return nil
    }

    private static func connectionType(serviceName: String?, interfaceName: String?, wifiDevice: String?) -> String {
        if let interfaceName, interfaceName == wifiDevice {
            return "Wi-Fi"
        }
        let service = serviceName?.lowercased() ?? ""
        if service.contains("wi-fi") || service.contains("airport") {
            return "Wi-Fi"
        }
        if service.contains("ethernet") || service.contains("thunderbolt") || service.contains("usb") {
            return "Ethernet"
        }
        return serviceName ?? interfaceName ?? "Unknown"
    }

    private static func wifiDetails(device: String) -> (ssid: String?, bandText: String?, channelText: String?, authType: String?, phyMode: String?, bssid: String?, rssi: Int?, noise: Int?, linkSpeedMbps: Int?) {
        let ipconfigText = run("/usr/sbin/ipconfig", ["getsummary", device])
        let airportPath = "/System/Library/PrivateFrameworks/Apple80211.framework/Versions/Current/Resources/airport"
        var text = run(airportPath, ["-I"])
        if text.isEmpty {
            text = run("/usr/sbin/networksetup", ["-getairportnetwork", device])
        }
        let networkSetupSSID = ssidFromNetworkSetup(text)
        let ssid = summaryValue("SSID", in: ipconfigText) ?? value(after: " SSID:", in: text) ?? networkSetupSSID
        let channel = value(after: " channel:", in: text) ?? summaryValue("Channel", in: ipconfigText)
        let auth = value(after: " link auth:", in: text) ?? summaryValue("Security", in: ipconfigText).map(cleanSecurityText)
        let phyMode = value(after: " PHY Mode:", in: text)
        let bssid = value(after: " BSSID:", in: text) ?? summaryValue("BSSID", in: ipconfigText)
        let rssi = value(after: " agrCtlRSSI:", in: text).flatMap { Int($0.components(separatedBy: .whitespaces).first ?? "") }
        let noise = value(after: " agrCtlNoise:", in: text).flatMap { Int($0.components(separatedBy: .whitespaces).first ?? "") }
        let speed = value(after: " lastTxRate:", in: text).flatMap { Int($0.components(separatedBy: .whitespaces).first ?? "") }
        return (ssid, bandText(channel: channel), channel, auth, phyMode, bssid, rssi, noise, speed)
    }

    private static func ssidFromNetworkSetup(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.lowercased().contains("not associated"),
              !trimmed.lowercased().contains("not a wi-fi interface") else {
            return nil
        }
        guard let value = trimmed.split(separator: ":", maxSplits: 1).last.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func summaryValue(_ key: String, in text: String) -> String? {
        for line in text.split(separator: "\n").map(String.init) {
            let pieces = line.split(separator: ":", maxSplits: 1).map(String.init)
            guard pieces.count == 2 else { continue }
            if pieces[0].trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(key) == .orderedSame {
                let value = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty || value == "<redacted>" ? nil : value
            }
        }
        return nil
    }

    private static func cleanSecurityText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "PSK", with: "Personal")
    }

    private static func bandText(channel: String?) -> String? {
        guard let channel else { return nil }
        let numberText = channel.split(separator: ",").first.map(String.init) ?? channel
        guard let channelNumber = Int(numberText.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        if channelNumber <= 14 {
            return "2.4 GHz"
        }
        if channelNumber >= 182 {
            return "6 GHz"
        }
        return "5 GHz"
    }

    private static func ethernetSpeedMbps(interface: String) -> Int? {
        let text = run("/sbin/ifconfig", [interface])
        guard let mediaLine = text.split(separator: "\n").first(where: { $0.contains("media:") }) else {
            return nil
        }
        let line = String(mediaLine)
        if let range = line.range(of: #"([0-9]+)Gbase|([0-9]+)G"#, options: .regularExpression) {
            let match = String(line[range])
            let number = Int(match.filter(\.isNumber)) ?? 0
            return number * 1000
        }
        if let range = line.range(of: #"([0-9]+)base|([0-9]+)Mb"#, options: .regularExpression) {
            let match = String(line[range])
            return Int(match.filter(\.isNumber))
        }
        return nil
    }

    private static func networkDetails(interface: String?, serviceName: String?) -> (ipv4: String?, router: String?, subnet: String?, mac: String?) {
        let ifconfigText = interface.map { run("/sbin/ifconfig", [$0]) } ?? ""
        let infoText = serviceName.map { run("/usr/sbin/networksetup", ["-getinfo", $0]) } ?? ""
        return (
            ipv4: firstIfconfigValue(prefix: "inet ", in: ifconfigText) ?? networkSetupValue(prefix: "IP address:", in: infoText),
            router: networkSetupValue(prefix: "Router:", in: infoText),
            subnet: networkSetupValue(prefix: "Subnet mask:", in: infoText),
            mac: firstIfconfigValue(prefix: "ether ", in: ifconfigText)
        )
    }

    private static func firstIfconfigValue(prefix: String, in text: String) -> String? {
        for line in text.split(separator: "\n").map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(prefix) {
                let value = trimmed.dropFirst(prefix.count).split(separator: " ").first.map(String.init)
                return value?.isEmpty == false ? value : nil
            }
        }
        return nil
    }

    private static func networkSetupValue(prefix: String, in text: String) -> String? {
        for line in text.split(separator: "\n").map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(prefix) {
                let value = trimmed.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty || value == "none" ? nil : value
            }
        }
        return nil
    }

    private static func parseHardwarePorts(_ text: String) -> [(port: String, device: String)] {
        var output: [(port: String, device: String)] = []
        var currentPort: String?
        for line in text.split(separator: "\n").map(String.init) {
            if line.hasPrefix("Hardware Port:") {
                currentPort = line.replacingOccurrences(of: "Hardware Port:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            } else if line.hasPrefix("Device:"), let port = currentPort {
                let device = line.replacingOccurrences(of: "Device:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                output.append((port, device))
                currentPort = nil
            }
        }
        return output
    }

    private static func parseDefaultInterface(_ text: String) -> String? {
        for line in text.split(separator: "\n").map(String.init) where line.trimmingCharacters(in: .whitespaces).hasPrefix("interface:") {
            return line.replacingOccurrences(of: "interface:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return nil
    }

    private static func value(after prefix: String, in text: String) -> String? {
        for line in text.split(separator: "\n").map(String.init) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanPrefix = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix(cleanPrefix) {
                let value = trimmed.dropFirst(cleanPrefix.count).trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }

    private static func run(_ executable: String, _ arguments: [String]) -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output
        do {
            try process.run()
            process.waitUntilExit()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}

struct NetworkSample: Identifiable {
    let id = UUID()
    let date: Date
    let downloadBytesPerSecond: Double
    let uploadBytesPerSecond: Double
    let pingMilliseconds: Double?
    let online: Bool
    let primaryOnline: Bool
    let verificationHost: String?
    let fullLoadActive: Bool
    let fullUploadActive: Bool
}

struct UniFiSample: Identifiable {
    let id = UUID()
    let date: Date
    let downloadBytesPerSecond: Double
    let uploadBytesPerSecond: Double
    let latencyMilliseconds: Double?
    let clientCount: Int?
    let wanStatus: String
}

struct ServerPreset: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let value: String
}

enum TransferDirection: String {
    case download
    case upload

    var label: String {
        switch self {
        case .download: "Download"
        case .upload: "Upload"
        }
    }

    var runningLabel: String {
        switch self {
        case .download: "Downloading"
        case .upload: "Uploading"
        }
    }
}

struct PingTargetStatus: Identifiable {
    let id: UUID
    var name: String
    var host: String
    var lastPingMilliseconds: Double?
    var remoteAddress: String?
    var lastUpdatedAt: Date?
    var online: Bool?
    var attempts: Int
    var failures: Int

    init(
        id: UUID = UUID(),
        name: String,
        host: String,
        lastPingMilliseconds: Double? = nil,
        remoteAddress: String? = nil,
        lastUpdatedAt: Date? = nil,
        online: Bool? = nil,
        attempts: Int = 0,
        failures: Int = 0
    ) {
        self.id = id
        self.name = name
        self.host = host
        self.lastPingMilliseconds = lastPingMilliseconds
        self.remoteAddress = remoteAddress
        self.lastUpdatedAt = lastUpdatedAt
        self.online = online
        self.attempts = attempts
        self.failures = failures
    }

    var rttText: String {
        guard let lastPingMilliseconds else { return online == false ? "Timeout" : "Waiting" }
        if lastPingMilliseconds < 100 {
            return String(format: "%.1f ms", lastPingMilliseconds)
        }
        return "\(Int(lastPingMilliseconds.rounded())) ms"
    }

    var lossText: String {
        guard attempts > 0 else { return "loss n/a" }
        let percent = Double(failures) / Double(attempts) * 100
        return String(format: "loss %.0f%%", percent)
    }

    var displayAddress: String {
        if let remoteAddress, !remoteAddress.isEmpty, remoteAddress != host {
            return "\(host) -> \(remoteAddress)"
        }
        return host
    }

    var color: Color {
        if online == false { return .red }
        guard let lastPingMilliseconds else { return .secondary }
        if lastPingMilliseconds >= 250 { return .orange }
        if lastPingMilliseconds >= 100 { return .yellow }
        return .green
    }
}

struct SpeedTestResult: Identifiable {
    let id = UUID()
    let date: Date
    let direction: TransferDirection
    let bytesTransferred: UInt64
    let duration: TimeInterval
    let bytesPerSecond: Double
    let connectionCount: Int
    let sourceURL: URL
    let remoteAddresses: [String]
    let errorMessage: String?
}

struct UniFiSnapshot {
    var siteName: String
    var wanStatus: String
    var wanDetail: String
    var healthText: String
    var clientCount: Int?
    var deviceCount: Int?
    var liveDownloadBytesPerSecond: Double?
    var liveUploadBytesPerSecond: Double?
    var latencyMilliseconds: Double?
    var uptimeSeconds: Double?
    var gatewayName: String?
    var gatewayModel: String?
    var gatewayVersion: String?
    var gatewayIPAddress: String?
    var gatewayMAC: String?
    var cpuPercent: Double?
    var memoryPercent: Double?
    var totalReceivedBytes: UInt64?
    var totalSentBytes: UInt64?
    var wifiClientCount: Int?
    var wiredClientCount: Int?
    var guestClientCount: Int?
    var topClients: [UniFiClientSummary]
    var devices: [UniFiDeviceSummary]
    var speedTest: UniFiSpeedTest?

    static let empty = UniFiSnapshot(
        siteName: "default",
        wanStatus: "n/a",
        wanDetail: "WAN details unavailable",
        healthText: "n/a",
        clientCount: nil,
        deviceCount: nil,
        liveDownloadBytesPerSecond: nil,
        liveUploadBytesPerSecond: nil,
        latencyMilliseconds: nil,
        uptimeSeconds: nil,
        gatewayName: nil,
        gatewayModel: nil,
        gatewayVersion: nil,
        gatewayIPAddress: nil,
        gatewayMAC: nil,
        cpuPercent: nil,
        memoryPercent: nil,
        totalReceivedBytes: nil,
        totalSentBytes: nil,
        wifiClientCount: nil,
        wiredClientCount: nil,
        guestClientCount: nil,
        topClients: [],
        devices: [],
        speedTest: nil
    )
}

struct UniFiDeviceSummary: Identifiable {
    enum Category {
        case accessPoint
        case `switch`
        case gateway
        case other
    }

    let id: String
    var name: String
    var type: String
    var model: String?
    var version: String?
    var ipAddress: String?
    var macAddress: String?
    var state: String?
    var uptimeSeconds: Double?
    var liveDownloadBytesPerSecond: Double?
    var liveUploadBytesPerSecond: Double?
    var totalReceivedBytes: UInt64?
    var totalSentBytes: UInt64?
    var clientCount: Int?
    var wirelessClientCount: Int?
    var wiredClientCount: Int?
    var experiencePercent: Double?
    var cpuPercent: Double?
    var memoryPercent: Double?
    var radioDetails: [String]

    var icon: String {
        switch category {
        case .accessPoint:
            return "wifi.router"
        case .switch:
            return "switch.2"
        case .gateway:
            return "router"
        case .other:
            return "network"
        }
    }

    var category: Category {
        let lower = "\(type) \(model ?? "")".lowercased()
        if lower.contains("uap") || lower.contains("access") || lower.contains("ap") {
            return .accessPoint
        }
        if lower.contains("switch") || lower.contains("usw") {
            return .switch
        }
        if lower.contains("gateway") || lower.contains("udm") || lower.contains("ugw") {
            return .gateway
        }
        return .other
    }

    var categoryText: String {
        switch category {
        case .accessPoint:
            return "Access Point"
        case .switch:
            return "Switch"
        case .gateway:
            return "Gateway"
        case .other:
            return "Device"
        }
    }

    var statusText: String {
        guard let state, !state.isEmpty else { return "n/a" }
        let lower = state.lowercased()
        if lower == "1" || lower == "connected" || lower == "online" {
            return "Online"
        }
        return state
    }

    var detailText: String {
        [model, ipAddress, version].compactMap { value in
            guard let value, !value.isEmpty else { return nil }
            return value
        }.joined(separator: " - ")
    }

    var uptimeText: String {
        guard let uptimeSeconds, uptimeSeconds > 0 else { return "n/a" }
        let days = Int(uptimeSeconds / 86_400)
        let hours = Int(uptimeSeconds.truncatingRemainder(dividingBy: 86_400) / 3_600)
        if days > 0 {
            return "\(days)d \(hours)h"
        }
        return "\(hours)h"
    }

    var liveThroughputText: String {
        "\(Self.formatMbps(liveDownloadBytesPerSecond)) down / \(Self.formatMbps(liveUploadBytesPerSecond)) up"
    }

    var totalTrafficText: String {
        let down = totalReceivedBytes.map(Self.formatData) ?? "n/a"
        let up = totalSentBytes.map(Self.formatData) ?? "n/a"
        return "\(down) down / \(up) up"
    }

    var clientText: String {
        if let wirelessClientCount, let wiredClientCount {
            return "\(wirelessClientCount) wireless / \(wiredClientCount) wired"
        }
        if let clientCount {
            return "\(clientCount)"
        }
        return "n/a"
    }

    var experienceText: String {
        guard let experiencePercent else { return "n/a" }
        return String(format: "%.0f%%", experiencePercent)
    }

    var resourceText: String {
        let cpu = cpuPercent.map { String(format: "%.0f%% CPU", $0) } ?? "CPU n/a"
        let memory = memoryPercent.map { String(format: "%.0f%% memory", $0) } ?? "memory n/a"
        return "\(cpu) / \(memory)"
    }

    private static func formatMbps(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond, bytesPerSecond > 0 else { return "0.0 Mbps" }
        return String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }

    private static func formatData(_ bytes: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: "%.1f %@", value, units[index])
    }
}

struct UniFiClientSummary: Identifiable {
    let id: String
    var name: String
    var ipAddress: String?
    var macAddress: String?
    var network: String?
    var isWired: Bool?
    var receivedBytes: UInt64?
    var sentBytes: UInt64?
    var liveDownloadBytesPerSecond: Double?
    var liveUploadBytesPerSecond: Double?

    var icon: String {
        isWired == true ? "cable.connector" : "wifi"
    }

    var detail: String {
        [ipAddress, macAddress, network].compactMap { value in
            guard let value, !value.isEmpty else { return nil }
            return value
        }.joined(separator: " - ")
    }

    var trafficText: String {
        let live = [Self.formatMbps(liveDownloadBytesPerSecond), Self.formatMbps(liveUploadBytesPerSecond)]
            .compactMap { $0 }
            .joined(separator: " / ")
        if !live.isEmpty {
            return live
        }
        let total = (receivedBytes ?? 0) + (sentBytes ?? 0)
        return Self.formatData(total)
    }

    var liveTrafficText: String {
        let down = Self.formatMbps(liveDownloadBytesPerSecond) ?? "0.0 Mbps"
        let up = Self.formatMbps(liveUploadBytesPerSecond) ?? "0.0 Mbps"
        return "\(down) down / \(up) up"
    }

    private static func formatMbps(_ bytesPerSecond: Double?) -> String? {
        guard let bytesPerSecond, bytesPerSecond > 0 else { return nil }
        return String(format: "%.1f Mbps", bytesPerSecond * 8 / 1_000_000)
    }

    private static func formatData(_ bytes: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        if index == 0 {
            return "\(Int(value)) \(units[index])"
        }
        return String(format: "%.1f %@", value, units[index])
    }
}

struct UniFiSpeedTest {
    let id = UUID()
    var downloadMbps: Double?
    var uploadMbps: Double?
    var latencyMilliseconds: Double?
    var statusText: String
    var serverText: String?
    var updatedAt = Date()

    var summaryText: String {
        switch (downloadMbps, uploadMbps) {
        case let (down?, up?):
            return "\(Self.formatMbps(down)) / \(Self.formatMbps(up))"
        case let (down?, nil):
            return "\(Self.formatMbps(down)) down"
        case let (nil, up?):
            return "\(Self.formatMbps(up)) up"
        default:
            return statusText.isEmpty ? "Pending" : statusText
        }
    }

    var detailText: String {
        var pieces: [String] = []
        if let latencyMilliseconds {
            pieces.append(String(format: "%.0f ms", latencyMilliseconds))
        }
        if let serverText, !serverText.isEmpty {
            pieces.append(serverText)
        }
        if !statusText.isEmpty {
            pieces.append(statusText)
        }
        return pieces.isEmpty ? "Router speed test" : pieces.joined(separator: " - ")
    }

    var hasMeasuredThroughput: Bool {
        (downloadMbps ?? 0) > 0 || (uploadMbps ?? 0) > 0
    }

    var ranAtText: String {
        updatedAt.formatted(date: .omitted, time: .standard)
    }

    var signature: String {
        "\(downloadMbps ?? 0)-\(uploadMbps ?? 0)-\(latencyMilliseconds ?? 0)-\(statusText)-\(serverText ?? "")"
    }

    private static func formatMbps(_ value: Double) -> String {
        if value >= 100 {
            return "\(Int(value.rounded())) Mbps"
        }
        return String(format: "%.1f Mbps", value)
    }
}

extension UniFiSpeedTest: Identifiable {}

enum UniFiDiagnosticCommand {
    case ping
    case traceroute

    var label: String {
        switch self {
        case .ping: "Ping"
        case .traceroute: "Traceroute"
        }
    }

    var commandCandidates: [String] {
        switch self {
        case .ping:
            return ["ping", "ping4"]
        case .traceroute:
            return ["traceroute", "traceroute4", "tracepath"]
        }
    }
}

struct UniFiDiagnosticResult {
    let date = Date()
    let command: UniFiDiagnosticCommand
    let target: String
    let output: String
}

struct RouterClientTransferResult {
    let downloadBytes: UInt64
    let uploadBytes: UInt64
    let duration: TimeInterval
    let downloadMbps: Double?
    let uploadMbps: Double?
    let detail: String

    var bytes: UInt64 {
        downloadBytes + uploadBytes
    }

    var summaryText: String {
        let down = downloadMbps.map { String(format: "%.1f Mbps down", $0) } ?? "down n/a"
        let up = uploadMbps.map { String(format: "%.1f Mbps up", $0) } ?? "up n/a"
        return "\(down) / \(up)"
    }
}

struct RouterClientLinkTestResult {
    let ping: PingResult
    let transfer: RouterClientTransferResult
    let timedOut: Bool

    var detail: String {
        timedOut ? "Router link test timed out. \(transfer.detail)" : transfer.detail
    }
}

struct LatencyAnalysis {
    let title: String
    let detail: String
    let color: Color
    let icon: String
    let evidenceRows: [(String, String)]
    let suspectRows: [(String, String)]
}

struct TracerouteResult: Identifiable {
    let id = UUID()
    let target: String
    let startedAt: Date
    let finishedAt: Date
    let exitCode: Int32
    let output: String
    let errorMessage: String?

    var succeeded: Bool {
        exitCode == 0 && errorMessage == nil
    }
}

struct NetworkEvent: Identifiable {
    enum Source {
        case mac
        case unifi

        var label: String {
            switch self {
            case .mac: "Mac"
            case .unifi: "UniFi"
            }
        }

        var color: Color {
            switch self {
            case .mac: .cyan
            case .unifi: .purple
            }
        }
    }

    enum Kind {
        case info
        case error
        case outage

        var icon: String {
            switch self {
            case .info: "info.circle"
            case .error: "exclamationmark.triangle"
            case .outage: "wifi.exclamationmark"
            }
        }

        var color: Color {
            switch self {
            case .info: .blue
            case .error: .orange
            case .outage: .red
            }
        }
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let source: Source
    let message: String
}

struct InterfaceCounters {
    let date: Date
    let receivedBytes: UInt64
    let sentBytes: UInt64
}

struct PingResult {
    let milliseconds: Double?
    let remoteAddress: String?
    let errorMessage: String?

    var isOnline: Bool {
        milliseconds != nil
    }
}

struct PingTargetProbe {
    let targetID: UUID
    let host: String
    let result: PingResult
}

struct SpeedTestConnectionResult {
    let bytesDownloaded: UInt64
    let duration: TimeInterval
    let exitCode: Int32
    let remoteAddresses: [String]
    let message: String?

    var succeeded: Bool {
        bytesDownloaded > 0 && (exitCode == 0 || exitCode == 28)
    }
}

enum SpeedTestRunner {
    static func run(sourceURL: URL, sourceURLs: [URL], direction: TransferDirection, duration: TimeInterval, connections: Int) async -> SpeedTestResult {
        let startedAt = Date()
        let deadline = startedAt.addingTimeInterval(duration)
        let connectionCount = max(connections, 1)
        let urls = sourceURLs.isEmpty ? [sourceURL] : sourceURLs

        let results = await withTaskGroup(of: SpeedTestConnectionResult.self, returning: [SpeedTestConnectionResult].self) { group in
            for index in 0..<connectionCount {
                group.addTask {
                    await runConnection(index: index, sourceURLs: urls, direction: direction, deadline: deadline)
                }
            }

            var collected: [SpeedTestConnectionResult] = []
            for await result in group {
                collected.append(result)
            }
            return collected
        }

        let elapsed = max(Date().timeIntervalSince(startedAt), 0.1)
        let bytes = results.reduce(UInt64(0)) { $0 + $1.bytesDownloaded }
        let failures = results.filter { !$0.succeeded }
        let remoteAddresses = unique(results.flatMap(\.remoteAddresses))
        let error = bytes == 0 ? failures.compactMap(\.message).first ?? "No download data received" : nil

        return SpeedTestResult(
            date: startedAt,
            direction: direction,
            bytesTransferred: bytes,
            duration: elapsed,
            bytesPerSecond: Double(bytes) / elapsed,
            connectionCount: connectionCount,
            sourceURL: sourceURL,
            remoteAddresses: remoteAddresses,
            errorMessage: error
        )
    }

    private static func runConnection(index: Int, sourceURLs: [URL], direction: TransferDirection, deadline: Date) async -> SpeedTestConnectionResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let startedAt = Date()
                var totalBytes: UInt64 = 0
                var lastExitCode: Int32 = 0
                var messages: [String] = []
                var remoteAddresses: [String] = []
                var attempt = 0

                while Date() < deadline {
                    let remaining = deadline.timeIntervalSinceNow
                    guard remaining > 0.25 else { break }

                    let result = runCurlOnce(
                        index: index,
                        attempt: attempt,
                        sourceURL: sourceURLs[(attempt + index) % sourceURLs.count],
                        direction: direction,
                        maxTime: remaining
                    )
                    attempt += 1
                    let usefulBytes = usefulTransferBytes(result, direction: direction)
                    totalBytes += usefulBytes
                    lastExitCode = result.exitCode

                    for remoteAddress in result.remoteAddresses where !remoteAddresses.contains(remoteAddress) {
                        remoteAddresses.append(remoteAddress)
                    }
                    if let message = result.message, !messages.contains(message) {
                        messages.append(message)
                    }
                    if direction == .download, usefulBytes == 0, result.bytesDownloaded > 0 {
                        let message = "Download endpoint returned only \(result.bytesDownloaded) bytes"
                        if !messages.contains(message) {
                            messages.append(message)
                        }
                    }

                    if usefulBytes == 0, result.exitCode != 28 {
                        Thread.sleep(forTimeInterval: min(0.5, max(0.05, deadline.timeIntervalSinceNow)))
                    }
                }

                continuation.resume(
                    returning: SpeedTestConnectionResult(
                        bytesDownloaded: totalBytes,
                        duration: Date().timeIntervalSince(startedAt),
                        exitCode: totalBytes > 0 ? 0 : lastExitCode,
                        remoteAddresses: remoteAddresses,
                        message: messages.first
                    )
                )
            }
        }
    }

    private static func runCurlOnce(index: Int, attempt: Int, sourceURL: URL, direction: TransferDirection, maxTime: TimeInterval) -> SpeedTestConnectionResult {
        let process = Process()
        let output = Pipe()
        let testURL = cacheBustedURL(sourceURL, index: index, attempt: attempt)
        let startedAt = Date()

        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = curlArguments(for: direction, url: testURL, maxTime: maxTime)
        process.standardOutput = output
        process.standardError = output

        do {
            try process.run()
            process.waitUntilExit()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            let metricName = direction == .download ? "size_download" : "size_upload"
            let bytes = UInt64(parseMetric(metricName, in: text))
            let measuredDuration = parseMetric("time_total", in: text)
            let elapsed = measuredDuration > 0 ? measuredDuration : Date().timeIntervalSince(startedAt)
            let remoteAddress = parseStringMetric("remote_ip", in: text)
            return SpeedTestConnectionResult(
                bytesDownloaded: bytes,
                duration: elapsed,
                exitCode: process.terminationStatus,
                remoteAddresses: remoteAddress.map { [$0] } ?? [],
                message: text.firstMeaningfulLine()
            )
        } catch {
            return SpeedTestConnectionResult(
                bytesDownloaded: 0,
                duration: Date().timeIntervalSince(startedAt),
                exitCode: -1,
                remoteAddresses: [],
                message: error.localizedDescription
            )
        }
    }

    private static func usefulTransferBytes(_ result: SpeedTestConnectionResult, direction: TransferDirection) -> UInt64 {
        if direction == .upload {
            return result.bytesDownloaded
        }
        if result.exitCode == 28, result.bytesDownloaded > 0 {
            return result.bytesDownloaded
        }
        if result.bytesDownloaded >= minimumUsefulDownloadBytes {
            return result.bytesDownloaded
        }
        return 0
    }

    private static func cacheBustedURL(_ url: URL, index: Int, attempt: Int) -> String {
        let separator = url.query == nil ? "?" : "&"
        return "\(url.absoluteString)\(separator)connection=\(index)&attempt=\(attempt)&cacheBust=\(UUID().uuidString)"
    }

    private static func curlArguments(for direction: TransferDirection, url: String, maxTime: TimeInterval) -> [String] {
        var arguments = [
            "--location",
            "--silent",
            "--show-error",
            "--output",
            "/dev/null",
            "--max-time",
            String(format: "%.2f", max(0.5, maxTime)),
            "--connect-timeout",
            String(format: "%.2f", min(5, max(0.5, maxTime)))
        ]

        if direction == .upload {
            arguments.append(contentsOf: ["--upload-file", "/dev/zero"])
        }

        arguments.append(contentsOf: [
            "--write-out",
            "\nsize_download=%{size_download}\nsize_upload=%{size_upload}\ntime_total=%{time_total}\nspeed_download=%{speed_download}\nspeed_upload=%{speed_upload}\nremote_ip=%{remote_ip}\n",
            url
        ])
        return arguments
    }

    private static func parseMetric(_ name: String, in text: String) -> Double {
        for line in text.split(separator: "\n") {
            let pieces = line.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2, pieces[0] == name {
                return Double(pieces[1]) ?? 0
            }
        }
        return 0
    }

    private static func parseStringMetric(_ name: String, in text: String) -> String? {
        for line in text.split(separator: "\n") {
            let pieces = line.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2, pieces[0] == name {
                let value = pieces[1].trimmingCharacters(in: .whitespacesAndNewlines)
                return value.isEmpty ? nil : value
            }
        }
        return nil
    }

    private static func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var output: [String] = []
        for value in values where !seen.contains(value) {
            seen.insert(value)
            output.append(value)
        }
        return output
    }
}

enum UniFiClientError: LocalizedError {
    case invalidResponse
    case httpStatus(Int)
    case loginRejected
    case api(String)
    case noStatusData

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "UniFi returned an unreadable response"
        case let .httpStatus(code):
            return "UniFi API returned HTTP \(code)"
        case .loginRejected:
            return "UniFi rejected the login. Check the local username/password and make sure this account can open the Network app."
        case let .api(message):
            return message
        case .noStatusData:
            return "UniFi status endpoints did not return data"
        }
    }
}

final class UniFiClient: NSObject, URLSessionDelegate, @unchecked Sendable {
    private enum APIStyle {
        case unifiOS
        case legacy

        var loginPath: String {
            switch self {
            case .unifiOS: "/api/auth/login"
            case .legacy: "/api/login"
            }
        }

        var apiPrefix: String {
            switch self {
            case .unifiOS: "/proxy/network/api"
            case .legacy: "/api"
            }
        }
    }

    private let baseURL: URL
    private let site: String
    private let apiKey: String?
    private var session: URLSession!
    private var csrfToken: String?
    private var cookies: [String: String] = [:]
    private var apiStyle: APIStyle = .unifiOS

    init(baseURL: URL, site: String, apiKey: String?) {
        self.baseURL = Self.normalizedConsoleURL(baseURL)
        self.site = site
        self.apiKey = apiKey
        super.init()

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpCookieStorage = HTTPCookieStorage()
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 30
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    private static func normalizedConsoleURL(_ url: URL) -> URL {
        url
    }

    func login(username: String, password: String) async throws -> UniFiSnapshot {
        var lastError: Error?
        for style in [APIStyle.unifiOS, .legacy] {
            do {
                _ = try await request(
                    path: style.loginPath,
                    method: "POST",
                    body: ["username": username, "password": password, "remember": true],
                    treatUnauthorizedAsLoginFailure: true
                )
            } catch {
                if lastError == nil || !Self.isLoginRejected(error) {
                    lastError = error
                }
                continue
            }
            apiStyle = style
            return try await snapshot()
        }
        throw lastError ?? UniFiClientError.loginRejected
    }

    private static func isLoginRejected(_ error: Error) -> Bool {
        if let error = error as? UniFiClientError, case .loginRejected = error {
            return true
        }
        return false
    }

    func snapshot(speedTest: UniFiSpeedTest? = nil) async throws -> UniFiSnapshot {
        if apiKey != nil, let snapshot = try await officialIntegrationSnapshot(speedTest: speedTest) {
            return snapshot
        }

        let prefix = apiStyle.apiPrefix
        async let sites = optionalRequest(path: "\(prefix)/self/sites")
        async let health = optionalRequest(path: "\(prefix)/s/\(site)/stat/health")
        async let clients = optionalRequest(path: "\(prefix)/s/\(site)/stat/sta")
        async let devices = optionalRequest(path: "\(prefix)/s/\(site)/stat/device")
        async let status = speedTest == nil ? optionalSpeedTestStatus() : speedTest

        let collected = await (sites: sites, health: health, clients: clients, devices: devices, speed: status)
        if collected.sites == nil, collected.health == nil, collected.clients == nil, collected.devices == nil, collected.speed == nil {
            throw UniFiClientError.noStatusData
        }

        return parseSnapshot(
            sitesJSON: collected.sites,
            healthJSON: collected.health,
            clientsJSON: collected.clients,
            devicesJSON: collected.devices,
            speedTest: collected.speed
        )
    }

    func fastMetricsSnapshot(current: UniFiSnapshot) async throws -> UniFiSnapshot {
        let prefix = apiStyle.apiPrefix
        async let health = optionalRequest(path: "\(prefix)/s/\(site)/stat/health")
        async let devices = optionalRequest(path: "\(prefix)/s/\(site)/stat/device")
        let collected = await (health: health, devices: devices)
        if collected.health == nil, collected.devices == nil {
            throw UniFiClientError.noStatusData
        }
        return mergeFastMetrics(current: current, healthJSON: collected.health, devicesJSON: collected.devices)
    }

    private func officialIntegrationSnapshot(speedTest: UniFiSpeedTest?) async throws -> UniFiSnapshot? {
        guard apiKey != nil else { return nil }
        let sitesJSON = try await request(path: "/proxy/network/integration/v1/sites?offset=0&limit=200")
        let sites = Self.dataArray(sitesJSON)
        guard !sites.isEmpty else { return nil }

        let selectedSite = Self.selectSite(from: sites, requestedSite: site) ?? sites[0]
        guard let siteID = Self.string(selectedSite, keys: ["id"]) else {
            return nil
        }

        async let clients = optionalRequest(path: "/proxy/network/integration/v1/sites/\(siteID)/clients?offset=0&limit=200")
        async let devices = optionalRequest(path: "/proxy/network/integration/v1/sites/\(siteID)/devices?offset=0&limit=200")
        async let health = optionalRequest(path: "\(apiStyle.apiPrefix)/s/\(site)/stat/health")
        async let internalDevices = optionalRequest(path: "\(apiStyle.apiPrefix)/s/\(site)/stat/device")
        async let internalClients = optionalRequest(path: "\(apiStyle.apiPrefix)/s/\(site)/stat/sta")
        let collected = await (clients: clients, devices: devices, health: health, internalDevices: internalDevices, internalClients: internalClients)
        let healthItems = Self.dataArray(collected.health)
        let wan = healthItems.first { Self.matchesSubsystem($0, names: ["wan"]) }
        let www = healthItems.first { Self.matchesSubsystem($0, names: ["www", "internet"]) }
        let internalDeviceItems = Self.dataArray(collected.internalDevices)
        let integrationDeviceItems = Self.dataArray(collected.devices)
        let gateway = Self.gatewayDevice(from: internalDeviceItems)
        let deviceSummaries = Self.devices(from: internalDeviceItems.isEmpty ? integrationDeviceItems : internalDeviceItems)
        let topClients = Self.topClients(from: Self.dataArray(collected.internalClients), fallback: Self.dataArray(collected.clients))
        let healthSource = www ?? wan
        let wanStatus = Self.string(wan, keys: ["status", "state"]) ?? Self.string(www, keys: ["status", "state"]) ?? "n/a"
        let healthText = Self.string(healthSource, keys: ["status", "state", "health"]) ?? "n/a"
        let detailPieces = [
            Self.string(wan, keys: ["wan_ip", "ip", "gw"]),
            Self.string(wan, keys: ["isp_name", "isp", "name"])
        ].compactMap { value in
            value?.isEmpty == false ? value : nil
        }

        return UniFiSnapshot(
            siteName: Self.string(selectedSite, keys: ["name", "description", "internalReference"]) ?? site,
            wanStatus: wanStatus,
            wanDetail: detailPieces.isEmpty ? "Official API connected" : detailPieces.joined(separator: " - "),
            healthText: healthText,
            clientCount: collected.clients.map { Self.responseCount($0) },
            deviceCount: collected.devices.map { Self.responseCount($0) },
            liveDownloadBytesPerSecond: Self.rate(wan, keys: ["rx_bytes-r", "rx_bytes_r", "down", "download"]),
            liveUploadBytesPerSecond: Self.rate(wan, keys: ["tx_bytes-r", "tx_bytes_r", "up", "upload"]),
            latencyMilliseconds: Self.double(healthSource, keys: ["latency", "gw_latency", "speedtest_lastrun_ping"]),
            uptimeSeconds: Self.double(gateway, keys: ["uptime"]),
            gatewayName: Self.string(gateway, keys: ["name", "display_name", "model"]),
            gatewayModel: Self.string(gateway, keys: ["model", "model_display", "type"]),
            gatewayVersion: Self.string(gateway, keys: ["version", "firmware_version"]),
            gatewayIPAddress: Self.string(gateway, keys: ["ip", "connect_request_ip"]),
            gatewayMAC: Self.string(gateway, keys: ["mac"]),
            cpuPercent: Self.percent(Self.double(gateway, keys: ["system-stats.cpu", "cpu", "cpu_usage"])),
            memoryPercent: Self.percent(Self.double(gateway, keys: ["system-stats.mem", "mem", "mem_usage"])),
            totalReceivedBytes: Self.uint64(wan, keys: ["rx_bytes", "bytes-r", "rx_bytes_total"]),
            totalSentBytes: Self.uint64(wan, keys: ["tx_bytes", "bytes-s", "tx_bytes_total"]),
            wifiClientCount: topClients.filter { $0.isWired == false }.count,
            wiredClientCount: topClients.filter { $0.isWired == true }.count,
            guestClientCount: Self.int(wan, keys: ["num_guest"]) ?? topClients.filter { ($0.network ?? "").lowercased().contains("guest") }.count,
            topClients: topClients,
            devices: deviceSummaries,
            speedTest: speedTest
        )
    }

    func runSpeedTest() async throws -> UniFiSpeedTest {
        _ = try await request(
            path: "\(apiStyle.apiPrefix)/s/\(site)/cmd/devmgr",
            method: "POST",
            body: ["cmd": "speedtest"]
        )

        var latest = UniFiSpeedTest(
            downloadMbps: nil,
            uploadMbps: nil,
            latencyMilliseconds: nil,
            statusText: "Starting",
            serverText: nil
        )

        for attempt in 0..<30 {
            try await Task.sleep(nanoseconds: 2_000_000_000)
            latest = try await speedTestStatus()

            if latest.hasMeasuredThroughput, attempt >= 3 {
                return latest
            }
            if latest.statusText.lowercased().contains("fail") {
                throw UniFiClientError.api(latest.statusText)
            }
        }

        return latest
    }

    func runDiagnostic(command: UniFiDiagnosticCommand, target: String) async throws -> UniFiDiagnosticResult {
        var lastError: Error?
        for candidate in command.commandCandidates {
            do {
                let json = try await request(
                    path: "\(apiStyle.apiPrefix)/s/\(site)/cmd/devmgr",
                    method: "POST",
                    body: ["cmd": candidate, "host": target, "target": target, "addr": target]
                )
                let output = Self.diagnosticOutput(from: json)
                if !output.isEmpty {
                    return UniFiDiagnosticResult(command: command, target: target, output: output)
                }
                lastError = UniFiClientError.api("Router returned no \(command.label.lowercased()) output")
            } catch {
                lastError = error
            }
        }
        throw lastError ?? UniFiClientError.api("Router \(command.label.lowercased()) is not exposed by this UniFi API version")
    }

    nonisolated func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }

    private func optionalRequest(path: String) async -> [String: Any]? {
        try? await request(path: path)
    }

    private func optionalSpeedTestStatus() async -> UniFiSpeedTest? {
        try? await speedTestStatus()
    }

    private func speedTestStatus() async throws -> UniFiSpeedTest {
        let json = try await request(
            path: "\(apiStyle.apiPrefix)/s/\(site)/cmd/devmgr",
            method: "POST",
            body: ["cmd": "speedtest-status"]
        )
        return parseSpeedTest(json)
    }

    private func request(
        path: String,
        method: String = "GET",
        body: [String: Any]? = nil,
        treatUnauthorizedAsLoginFailure: Bool = false
    ) async throws -> [String: Any] {
        guard let url = URL(string: path, relativeTo: baseURL)?.absoluteURL else {
            throw UniFiClientError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.setValue(baseURL.absoluteString, forHTTPHeaderField: "Origin")
        request.setValue(baseURL.absoluteString, forHTTPHeaderField: "Referer")
        if let apiKey {
            request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        }
        if !cookies.isEmpty {
            let header = cookies
                .map { "\($0.key)=\($0.value)" }
                .sorted()
                .joined(separator: "; ")
            request.setValue(header, forHTTPHeaderField: "Cookie")
        }
        if let csrfToken, method != "GET" {
            request.setValue(csrfToken, forHTTPHeaderField: "X-CSRF-Token")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UniFiClientError.invalidResponse
        }

        if let token = header("X-CSRF-Token", in: http) ?? header("x-csrf-token", in: http) {
            csrfToken = token
        }
        storeCookies(from: http, url: url)
        if http.statusCode == 401, treatUnauthorizedAsLoginFailure {
            throw UniFiClientError.loginRejected
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = Self.responseMessage(from: data)
            if let message, !message.isEmpty {
                throw UniFiClientError.api("UniFi API HTTP \(http.statusCode): \(message)")
            }
            throw UniFiClientError.httpStatus(http.statusCode)
        }
        guard !data.isEmpty else {
            return [:]
        }

        let object = try JSONSerialization.jsonObject(with: data)
        guard let json = object as? [String: Any] else {
            throw UniFiClientError.invalidResponse
        }
        if let meta = json["meta"] as? [String: Any],
           let rc = meta["rc"] as? String,
           rc.caseInsensitiveCompare("error") == .orderedSame {
            let message = (meta["msg"] as? String) ?? "UniFi API error"
            throw UniFiClientError.api(message)
        }
        storeTokenIfPresent(in: json)
        return json
    }

    private func storeCookies(from response: HTTPURLResponse, url: URL) {
        var headers: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            let name = String(describing: key)
            if name.caseInsensitiveCompare("Set-Cookie") == .orderedSame {
                headers["Set-Cookie"] = String(describing: value)
            }
        }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: headers, for: url) {
            cookies[cookie.name] = cookie.value
        }
        if let raw = headers["Set-Cookie"] {
            for chunk in raw.components(separatedBy: ", ") {
                let pair = chunk.split(separator: ";", maxSplits: 1).first ?? ""
                let pieces = pair.split(separator: "=", maxSplits: 1).map(String.init)
                if pieces.count == 2, !pieces[0].isEmpty {
                    if pieces[1].isEmpty {
                        cookies[pieces[0]] = nil
                    } else {
                        cookies[pieces[0]] = pieces[1]
                    }
                }
            }
        }
    }

    private func storeTokenIfPresent(in json: [String: Any]) {
        if let token = Self.string(json, keys: ["token", "accessToken", "access_token"]) {
            cookies["TOKEN"] = token
        }
        if let data = json["data"] as? [String: Any],
           let token = Self.string(data, keys: ["token", "accessToken", "access_token"]) {
            cookies["TOKEN"] = token
        }
    }

    private static func responseMessage(from data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let message = object["message"] as? String {
                return message
            }
            if let error = object["error"] as? [String: Any] {
                return (error["message"] as? String) ?? (error["code"] as? String)
            }
            if let meta = object["meta"] as? [String: Any] {
                return (meta["msg"] as? String) ?? (meta["rc"] as? String)
            }
        }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func diagnosticOutput(from json: [String: Any]) -> String {
        if let output = string(json, keys: ["output", "result", "message", "msg"]) {
            return output
        }
        for item in dataArray(json) {
            if let output = string(item, keys: ["output", "result", "message", "msg"]) {
                return output
            }
        }
        if let data = json["data"] {
            return String(describing: data)
        }
        return ""
    }

    private func header(_ name: String, in response: HTTPURLResponse) -> String? {
        for (key, value) in response.allHeaderFields {
            if String(describing: key).caseInsensitiveCompare(name) == .orderedSame {
                return String(describing: value)
            }
        }
        return nil
    }

    private func parseSnapshot(
        sitesJSON: [String: Any]?,
        healthJSON: [String: Any]?,
        clientsJSON: [String: Any]?,
        devicesJSON: [String: Any]?,
        speedTest: UniFiSpeedTest?
    ) -> UniFiSnapshot {
        let sites = Self.dataArray(sitesJSON)
        let healthItems = Self.dataArray(healthJSON)
        let wan = healthItems.first { Self.matchesSubsystem($0, names: ["wan"]) }
        let www = healthItems.first { Self.matchesSubsystem($0, names: ["www", "internet"]) }
        let devices = Self.dataArray(devicesJSON)
        let clients = Self.dataArray(clientsJSON)
        let gateway = Self.gatewayDevice(from: devices)
        let deviceSummaries = Self.devices(from: devices)
        let topClients = Self.topClients(from: clients, fallback: [])
        let selectedSite = sites.first { Self.string($0, keys: ["name"]) == site }
        let siteName = Self.string(selectedSite, keys: ["desc", "description", "name"]) ?? site
        let healthSource = www ?? wan
        let healthText = Self.string(healthSource, keys: ["status", "state", "health"]) ?? "n/a"
        let wanStatus = Self.string(wan, keys: ["status", "state"]) ?? Self.string(www, keys: ["status", "state"]) ?? "n/a"

        let detailPieces = [
            Self.string(wan, keys: ["wan_ip", "ip", "gw"]),
            Self.string(wan, keys: ["isp_name", "isp", "name"])
        ].compactMap { value in
            value?.isEmpty == false ? value : nil
        }

        let inferredSpeedTest = speedTest ?? parseSpeedTestFromHealth(www)
        return UniFiSnapshot(
            siteName: siteName,
            wanStatus: wanStatus,
            wanDetail: detailPieces.isEmpty ? "WAN details unavailable" : detailPieces.joined(separator: " - "),
            healthText: healthText,
            clientCount: clientsJSON.map { Self.dataArray($0).count },
            deviceCount: devicesJSON.map { Self.dataArray($0).count },
            liveDownloadBytesPerSecond: Self.rate(wan, keys: ["rx_bytes-r", "rx_bytes_r", "down", "download"]),
            liveUploadBytesPerSecond: Self.rate(wan, keys: ["tx_bytes-r", "tx_bytes_r", "up", "upload"]),
            latencyMilliseconds: Self.double(healthSource, keys: ["latency", "gw_latency", "speedtest_lastrun_ping"]),
            uptimeSeconds: Self.double(gateway, keys: ["uptime"]),
            gatewayName: Self.string(gateway, keys: ["name", "display_name", "model"]),
            gatewayModel: Self.string(gateway, keys: ["model", "model_display", "type"]),
            gatewayVersion: Self.string(gateway, keys: ["version", "firmware_version"]),
            gatewayIPAddress: Self.string(gateway, keys: ["ip", "connect_request_ip"]),
            gatewayMAC: Self.string(gateway, keys: ["mac"]),
            cpuPercent: Self.percent(Self.double(gateway, keys: ["system-stats.cpu", "cpu", "cpu_usage"])),
            memoryPercent: Self.percent(Self.double(gateway, keys: ["system-stats.mem", "mem", "mem_usage"])),
            totalReceivedBytes: Self.uint64(wan, keys: ["rx_bytes", "bytes-r", "rx_bytes_total"]),
            totalSentBytes: Self.uint64(wan, keys: ["tx_bytes", "bytes-s", "tx_bytes_total"]),
            wifiClientCount: topClients.filter { $0.isWired == false }.count,
            wiredClientCount: topClients.filter { $0.isWired == true }.count,
            guestClientCount: Self.int(wan, keys: ["num_guest"]) ?? topClients.filter { ($0.network ?? "").lowercased().contains("guest") }.count,
            topClients: topClients,
            devices: deviceSummaries,
            speedTest: inferredSpeedTest
        )
    }

    private func mergeFastMetrics(
        current: UniFiSnapshot,
        healthJSON: [String: Any]?,
        devicesJSON: [String: Any]?
    ) -> UniFiSnapshot {
        let healthItems = Self.dataArray(healthJSON)
        let wan = healthItems.first { Self.matchesSubsystem($0, names: ["wan"]) }
        let www = healthItems.first { Self.matchesSubsystem($0, names: ["www", "internet"]) }
        let devices = Self.dataArray(devicesJSON)
        let gateway = Self.gatewayDevice(from: devices)
        let healthSource = www ?? wan
        let detailPieces = [
            Self.string(wan, keys: ["wan_ip", "ip", "gw"]),
            Self.string(wan, keys: ["isp_name", "isp", "name"])
        ].compactMap { value in
            value?.isEmpty == false ? value : nil
        }

        return UniFiSnapshot(
            siteName: current.siteName,
            wanStatus: Self.string(wan, keys: ["status", "state"]) ?? Self.string(www, keys: ["status", "state"]) ?? current.wanStatus,
            wanDetail: detailPieces.isEmpty ? current.wanDetail : detailPieces.joined(separator: " - "),
            healthText: Self.string(healthSource, keys: ["status", "state", "health"]) ?? current.healthText,
            clientCount: current.clientCount,
            deviceCount: current.deviceCount,
            liveDownloadBytesPerSecond: Self.rate(wan, keys: ["rx_bytes-r", "rx_bytes_r", "down", "download"]) ?? current.liveDownloadBytesPerSecond,
            liveUploadBytesPerSecond: Self.rate(wan, keys: ["tx_bytes-r", "tx_bytes_r", "up", "upload"]) ?? current.liveUploadBytesPerSecond,
            latencyMilliseconds: Self.double(healthSource, keys: ["latency", "gw_latency", "speedtest_lastrun_ping"]) ?? current.latencyMilliseconds,
            uptimeSeconds: Self.double(gateway, keys: ["uptime"]) ?? current.uptimeSeconds,
            gatewayName: Self.string(gateway, keys: ["name", "display_name", "model"]) ?? current.gatewayName,
            gatewayModel: Self.string(gateway, keys: ["model", "model_display", "type"]) ?? current.gatewayModel,
            gatewayVersion: Self.string(gateway, keys: ["version", "firmware_version"]) ?? current.gatewayVersion,
            gatewayIPAddress: Self.string(gateway, keys: ["ip", "connect_request_ip"]) ?? current.gatewayIPAddress,
            gatewayMAC: Self.string(gateway, keys: ["mac"]) ?? current.gatewayMAC,
            cpuPercent: Self.percent(Self.double(gateway, keys: ["system-stats.cpu", "cpu", "cpu_usage"])) ?? current.cpuPercent,
            memoryPercent: Self.percent(Self.double(gateway, keys: ["system-stats.mem", "mem", "mem_usage"])) ?? current.memoryPercent,
            totalReceivedBytes: Self.uint64(wan, keys: ["rx_bytes", "bytes-r", "rx_bytes_total"]) ?? current.totalReceivedBytes,
            totalSentBytes: Self.uint64(wan, keys: ["tx_bytes", "bytes-s", "tx_bytes_total"]) ?? current.totalSentBytes,
            wifiClientCount: current.wifiClientCount,
            wiredClientCount: current.wiredClientCount,
            guestClientCount: current.guestClientCount,
            topClients: current.topClients,
            devices: current.devices,
            speedTest: current.speedTest
        )
    }

    private func parseSpeedTest(_ json: [String: Any]) -> UniFiSpeedTest {
        let item = Self.dataArray(json).first ?? json
        let server = Self.string(item, keys: ["server_desc", "server_name"]) ?? Self.string(item["server"] as? [String: Any], keys: ["provider", "name", "city"])
        let status = Self.string(item, keys: ["speedtest_status", "status", "status_text"]) ?? Self.statusSummaryText(item)
        return UniFiSpeedTest(
            downloadMbps: Self.megabits(Self.double(item, keys: ["xput_download", "xput_down", "download"])),
            uploadMbps: Self.megabits(Self.double(item, keys: ["xput_upload", "xput_up", "upload"])),
            latencyMilliseconds: Self.double(item, keys: ["latency", "ping"]),
            statusText: status,
            serverText: server
        )
    }

    private func parseSpeedTestFromHealth(_ item: [String: Any]?) -> UniFiSpeedTest? {
        guard let item else { return nil }
        let down = Self.megabits(Self.double(item, keys: ["xput_download", "xput_down"]))
        let up = Self.megabits(Self.double(item, keys: ["xput_upload", "xput_up"]))
        guard down != nil || up != nil else { return nil }
        return UniFiSpeedTest(
            downloadMbps: down,
            uploadMbps: up,
            latencyMilliseconds: Self.double(item, keys: ["latency"]),
            statusText: Self.string(item, keys: ["speedtest_status", "status"]) ?? "Last result",
            serverText: Self.string(item, keys: ["server_desc"])
        )
    }

    private static func dataArray(_ json: [String: Any]?) -> [[String: Any]] {
        guard let json else { return [] }
        if let data = json["data"] as? [[String: Any]] {
            return data
        }
        if let data = json["data"] as? [String: Any] {
            return [data]
        }
        return []
    }

    private static func gatewayDevice(from devices: [[String: Any]]) -> [String: Any]? {
        devices.first { device in
            let type = string(device, keys: ["type"])?.lowercased()
            let model = string(device, keys: ["model", "model_display"])?.lowercased()
            return type == "ugw" || model?.contains("udm") == true || model?.contains("gateway") == true
        } ?? devices.first
    }

    private static func devices(from devices: [[String: Any]]) -> [UniFiDeviceSummary] {
        devices.map { item in
            let mac = string(item, keys: ["mac", "macAddress"])
            let model = string(item, keys: ["model", "model_display", "shortname"])
            let type = string(item, keys: ["type", "device_type", "displayName"]) ?? model ?? "Device"
            return UniFiDeviceSummary(
                id: mac ?? string(item, keys: ["id", "_id"]) ?? UUID().uuidString,
                name: string(item, keys: ["name", "display_name", "displayName", "hostname"]) ?? model ?? mac ?? "UniFi Device",
                type: type,
                model: model,
                version: string(item, keys: ["version", "firmware_version"]),
                ipAddress: string(item, keys: ["ip", "connect_request_ip", "ipAddress"]),
                macAddress: mac,
                state: string(item, keys: ["state", "status"]),
                uptimeSeconds: double(item, keys: ["uptime"]),
                liveDownloadBytesPerSecond: rate(item, keys: ["rx_bytes-r", "rx_bytes_r", "down", "download", "rxRateBps"]),
                liveUploadBytesPerSecond: rate(item, keys: ["tx_bytes-r", "tx_bytes_r", "up", "upload", "txRateBps"]),
                totalReceivedBytes: uint64(item, keys: ["rx_bytes", "rxBytes", "bytes-r", "bytes_r", "stat.rx_bytes"]),
                totalSentBytes: uint64(item, keys: ["tx_bytes", "txBytes", "bytes-s", "bytes_s", "stat.tx_bytes"]),
                clientCount: int(item, keys: ["num_sta", "numSta", "clientCount", "user-num_sta"]),
                wirelessClientCount: int(item, keys: ["num_sta", "numSta", "wirelessClientCount", "user-num_sta"]),
                wiredClientCount: int(item, keys: ["num_wired_clients", "wiredClientCount"]),
                experiencePercent: percent(double(item, keys: ["satisfaction", "wifi_caps.max_satisfaction", "experience", "score"])),
                cpuPercent: percent(double(item, keys: ["system-stats.cpu", "cpu", "cpu_usage"])),
                memoryPercent: percent(double(item, keys: ["system-stats.mem", "mem", "memory", "mem_usage"])),
                radioDetails: radioDetails(from: item)
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func radioDetails(from item: [String: Any]) -> [String] {
        let radios = (item["radio_table"] as? [[String: Any]])
            ?? (item["radioTable"] as? [[String: Any]])
            ?? (item["radios"] as? [[String: Any]])
            ?? []
        return radios.compactMap { radio in
            let name = string(radio, keys: ["name", "radio", "radio_name", "band"]) ?? "Radio"
            let channel = string(radio, keys: ["channel", "channel_ng", "channel_na"])
            let utilization = percent(double(radio, keys: ["cu_total", "utilization", "radioUtilization"]))
            let clients = int(radio, keys: ["num_sta", "numSta", "clients"])
            let parts = [
                channel.map { "ch \($0)" },
                utilization.map { String(format: "%.0f%% util", $0) },
                clients.map { "\($0) clients" }
            ].compactMap { $0 }
            return parts.isEmpty ? name : "\(name): \(parts.joined(separator: " - "))"
        }
    }

    private static func topClients(from clients: [[String: Any]], fallback: [[String: Any]]) -> [UniFiClientSummary] {
        let source = clients.isEmpty ? fallback : clients
        return source.map { item in
            let mac = string(item, keys: ["mac", "macAddress"])
            let rx = uint64(item, keys: ["rx_bytes", "rxBytes", "bytes-r", "wired_rx_bytes", "wired-rx_bytes", "stat.rx_bytes"])
            let tx = uint64(item, keys: ["tx_bytes", "txBytes", "bytes-s", "wired_tx_bytes", "wired-tx_bytes", "stat.tx_bytes"])
            return UniFiClientSummary(
                id: mac ?? string(item, keys: ["id", "_id"]) ?? UUID().uuidString,
                name: string(item, keys: ["name", "hostname", "display_name", "displayName"]) ?? mac ?? "Client",
                ipAddress: string(item, keys: ["ip", "ipAddress"]),
                macAddress: mac,
                network: string(item, keys: ["network", "network_name", "networkName", "essid"]),
                isWired: isWired(item),
                receivedBytes: rx,
                sentBytes: tx,
                liveDownloadBytesPerSecond: rate(item, keys: ["rx_bytes-r", "rx_bytes_r", "wired_rx_bytes-r", "wired_rx_bytes_r", "down", "rxRateBps", "rx_rate", "rxRate"]),
                liveUploadBytesPerSecond: rate(item, keys: ["tx_bytes-r", "tx_bytes_r", "wired_tx_bytes-r", "wired_tx_bytes_r", "up", "txRateBps", "tx_rate", "txRate"])
            )
        }
        .sorted {
            (($0.liveDownloadBytesPerSecond ?? 0) + ($0.liveUploadBytesPerSecond ?? 0) + Double(($0.receivedBytes ?? 0) + ($0.sentBytes ?? 0)) / 1_000_000) >
            (($1.liveDownloadBytesPerSecond ?? 0) + ($1.liveUploadBytesPerSecond ?? 0) + Double(($1.receivedBytes ?? 0) + ($1.sentBytes ?? 0)) / 1_000_000)
        }
    }

    private static func isWired(_ item: [String: Any]) -> Bool? {
        if let wired = item["is_wired"] as? Bool ?? item["wired"] as? Bool {
            return wired
        }
        if let type = string(item, keys: ["type", "connectionType"])?.lowercased() {
            if type.contains("wired") || type.contains("ethernet") { return true }
            if type.contains("wireless") || type.contains("wifi") { return false }
        }
        if string(item, keys: ["essid", "radio", "radio_name"]) != nil {
            return false
        }
        return nil
    }

    private static func responseCount(_ json: [String: Any]) -> Int {
        if let total = json["totalCount"] as? Int {
            return total
        }
        if let total = json["totalCount"] as? NSNumber {
            return total.intValue
        }
        if let count = json["count"] as? Int {
            return count
        }
        if let count = json["count"] as? NSNumber {
            return count.intValue
        }
        return dataArray(json).count
    }

    private static func selectSite(from sites: [[String: Any]], requestedSite: String) -> [String: Any]? {
        let requested = requestedSite.lowercased()
        return sites.first { site in
            [
                string(site, keys: ["id"]),
                string(site, keys: ["internalReference"]),
                string(site, keys: ["name"])
            ]
            .compactMap { $0?.lowercased() }
            .contains(requested)
        }
    }

    private static func matchesSubsystem(_ item: [String: Any], names: Set<String>) -> Bool {
        let values = [
            string(item, keys: ["subsystem"]),
            string(item, keys: ["name"]),
            string(item, keys: ["type"])
        ].compactMap { $0?.lowercased() }
        return values.contains { names.contains($0) }
    }

    private static func string(_ item: [String: Any]?, keys: [String]) -> String? {
        guard let item else { return nil }
        for key in keys {
            if let value = nestedValue(item, key: key) as? String {
                return value
            }
            if let value = nestedValue(item, key: key) as? NSNumber {
                return value.stringValue
            }
        }
        return nil
    }

    private static func double(_ item: [String: Any]?, keys: [String]) -> Double? {
        guard let item else { return nil }
        for key in keys {
            if let value = nestedValue(item, key: key) as? Double {
                return value
            }
            if let value = nestedValue(item, key: key) as? Int {
                return Double(value)
            }
            if let value = nestedValue(item, key: key) as? NSNumber {
                return value.doubleValue
            }
            if let value = nestedValue(item, key: key) as? String, let double = Double(value) {
                return double
            }
        }
        return nil
    }

    private static func int(_ item: [String: Any]?, keys: [String]) -> Int? {
        double(item, keys: keys).map(Int.init)
    }

    private static func uint64(_ item: [String: Any]?, keys: [String]) -> UInt64? {
        guard let value = double(item, keys: keys), value >= 0 else { return nil }
        return UInt64(value)
    }

    private static func rate(_ item: [String: Any]?, keys: [String]) -> Double? {
        double(item, keys: keys)
    }

    private static func percent(_ value: Double?) -> Double? {
        guard let value else { return nil }
        return value <= 1 ? value * 100 : value
    }

    private static func nestedValue(_ item: [String: Any], key: String) -> Any? {
        if !key.contains(".") {
            return item[key]
        }
        var current: Any? = item
        for part in key.split(separator: ".").map(String.init) {
            current = (current as? [String: Any])?[part]
        }
        return current
    }

    private static func statusSummaryText(_ item: [String: Any]) -> String {
        if let status = double(item, keys: ["status_summary"]) {
            return status == 0 ? "Complete" : "Status \(Int(status))"
        }
        return "Pending"
    }

    private static func megabits(_ value: Double?) -> Double? {
        guard let value else { return nil }
        if value > 1_000_000 {
            return value / 1_000_000
        }
        return value
    }
}

final class ContinuousDownloadLoad: @unchecked Sendable {
    private let queue = DispatchQueue(label: "NetworkWatch.ContinuousDownloadLoad")
    private var processes: [Int: Process] = [:]
    private var sourceURLs: [URL] = []
    private var direction: TransferDirection = .download
    private var segmentDuration: TimeInterval = continuousDownloadSegmentDuration
    private var rateLimitBytesPerSecond: Int?
    private var running = false
    private var generation = 0

    func start(sourceURLs: [URL], direction: TransferDirection, connections: Int, segmentDuration: TimeInterval, rateLimitBytesPerSecond: Int?) {
        queue.async {
            self.stopLocked()
            self.generation += 1
            let generation = self.generation
            self.sourceURLs = sourceURLs
            self.direction = direction
            self.segmentDuration = segmentDuration
            self.rateLimitBytesPerSecond = rateLimitBytesPerSecond
            self.running = true

            for index in 0..<max(connections, 1) {
                self.launchConnection(index: index, generation: generation)
            }
        }
    }

    func stop() {
        queue.async {
            self.stopLocked()
        }
    }

    private func stopLocked() {
        running = false
        generation += 1
        let activeProcesses = Array(processes.values)
        processes.removeAll()
        for process in activeProcesses where process.isRunning {
            process.terminate()
        }
    }

    private func launchConnection(index: Int, generation: Int) {
        guard running, generation == self.generation, !sourceURLs.isEmpty else { return }

        let process = Process()
        let errorPipe = Pipe()
        let sourceURL = sourceURLs[index % sourceURLs.count]
        let testURL = cacheBustedURL(sourceURL, index: index)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        var arguments = [
            "--location",
            "--silent",
            "--show-error",
            "--output",
            "/dev/null",
            "--max-time",
            String(Int(segmentDuration.rounded(.up))),
            "--connect-timeout",
            "5",
        ]
        if direction == .upload {
            arguments.append(contentsOf: ["--upload-file", "/dev/zero"])
        }
        if let rateLimitBytesPerSecond {
            arguments.append(contentsOf: ["--limit-rate", "\(rateLimitBytesPerSecond)"])
        }
        arguments.append(testURL)
        process.arguments = arguments
        process.standardError = errorPipe

        process.terminationHandler = { [weak self] _ in
            guard let loader = self else { return }
            _ = try? errorPipe.fileHandleForReading.readToEnd()
            loader.queue.async {
                loader.processes[index] = nil
                guard loader.running, loader.generation == generation else { return }
                loader.launchConnection(index: index, generation: generation)
            }
        }

        do {
            processes[index] = process
            try process.run()
        } catch {
            processes[index] = nil
            guard running else { return }
            queue.asyncAfter(deadline: .now() + 1) { [weak self] in
                self?.launchConnection(index: index, generation: generation)
            }
        }
    }

    private func cacheBustedURL(_ url: URL, index: Int) -> String {
        let separator = url.query == nil ? "?" : "&"
        return "\(url.absoluteString)\(separator)continuous=\(index)&cacheBust=\(UUID().uuidString)"
    }
}

enum PingRunner {
    static func ping(host: String) async -> PingResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: "/sbin/ping")
                process.arguments = ["-c", "1", "-W", "1000", host]
                process.standardOutput = output
                process.standardError = output

                do {
                    try process.run()
                    process.waitUntilExit()
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    let remoteAddress = parsePingRemoteAddress(text)
                    if process.terminationStatus == 0, let ms = parsePingMilliseconds(text) {
                        continuation.resume(returning: PingResult(milliseconds: ms, remoteAddress: remoteAddress, errorMessage: nil))
                    } else {
                        continuation.resume(returning: PingResult(milliseconds: nil, remoteAddress: remoteAddress, errorMessage: text.firstLineOrFallback("Ping timeout")))
                    }
                } catch {
                    continuation.resume(returning: PingResult(milliseconds: nil, remoteAddress: nil, errorMessage: error.localizedDescription))
                }
            }
        }
    }

    private static func parsePingMilliseconds(_ text: String) -> Double? {
        guard let range = text.range(of: #"time[=<]([0-9.]+)\s*ms"#, options: .regularExpression) else {
            return nil
        }
        let match = String(text[range])
        guard let numberRange = match.range(of: #"[0-9.]+"#, options: .regularExpression) else {
            return nil
        }
        return Double(match[numberRange])
    }

    private static func parsePingRemoteAddress(_ text: String) -> String? {
        guard let firstLine = text.split(separator: "\n").first,
              let open = firstLine.firstIndex(of: "("),
              let close = firstLine[open...].firstIndex(of: ")") else {
            return nil
        }
        let start = firstLine.index(after: open)
        guard start < close else {
            return nil
        }
        let address = String(firstLine[start..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
        return address.isEmpty ? nil : address
    }
}

enum RouterClientLinkTestRunner {
    static func run(host: String, baseURL: URL, timeout: TimeInterval) async -> RouterClientLinkTestResult {
        await withTaskGroup(of: RouterClientLinkTestResult.self, returning: RouterClientLinkTestResult.self) { group in
            group.addTask {
                async let ping = PingRunner.ping(host: host)
                async let transfer = RouterClientTransferRunner.run(baseURL: baseURL)
                let result = await (ping, transfer)
                return RouterClientLinkTestResult(ping: result.0, transfer: result.1, timedOut: false)
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                return RouterClientLinkTestResult(
                    ping: PingResult(milliseconds: nil, remoteAddress: nil, errorMessage: "Router link test timed out"),
                    transfer: RouterClientTransferResult(
                        downloadBytes: 0,
                        uploadBytes: 0,
                        duration: timeout,
                        downloadMbps: nil,
                        uploadMbps: nil,
                        detail: "No complete router transfer result within \(Int(timeout)) seconds."
                    ),
                    timedOut: true
                )
            }
            let first = await group.next()!
            group.cancelAll()
            return first
        }
    }
}

enum RouterClientTransferRunner {
    static func run(baseURL: URL) async -> RouterClientTransferResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let startedAt = Date()
                let download = timedDownload(baseURL: baseURL, duration: 5)
                let upload = timedUpload(baseURL: baseURL, duration: 5)
                let elapsed = Date().timeIntervalSince(startedAt)
                let downMbps = download.bytes > 0 ? Double(download.bytes) * 8 / 1_000_000 / max(download.duration, 0.001) : nil
                let upMbps = upload.bytes > 0 ? Double(upload.bytes) * 8 / 1_000_000 / max(upload.duration, 0.001) : nil
                let detailParts = [
                    download.bytes > 0 ? "Downloaded \(formatBytes(download.bytes)) from router HTTP endpoints in \(String(format: "%.1f", download.duration))s." : "Router download endpoint did not return measurable data.",
                    upload.bytes > 0 ? "Uploaded \(formatBytes(upload.bytes)) to router HTTP endpoint in \(String(format: "%.1f", upload.duration))s." : "Router upload endpoint did not accept measurable data."
                ]
                continuation.resume(
                    returning: RouterClientTransferResult(
                        downloadBytes: download.bytes,
                        uploadBytes: upload.bytes,
                        duration: elapsed,
                        downloadMbps: downMbps,
                        uploadMbps: upMbps,
                        detail: detailParts.joined(separator: " ")
                    )
                )
            }
        }
    }

    private static func candidateURLs(baseURL: URL) -> [URL] {
        var urls = discoverAssetURLs(baseURL: baseURL)
        for fallback in [
            "/",
            "/favicon.ico",
            "/favicon.svg",
            "/apple-touch-icon.png",
            "/assets/images/1024.png"
        ].compactMap({ URL(string: $0, relativeTo: baseURL)?.absoluteURL }) where !urls.contains(fallback) {
            urls.append(fallback)
        }
        return urls
    }

    private static func discoverAssetURLs(baseURL: URL) -> [URL] {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = [
            "--insecure",
            "--location",
            "--silent",
            "--show-error",
            "--max-time",
            "5",
            baseURL.absoluteString
        ]
        process.standardOutput = output
        process.standardError = output
        do {
            try process.run()
            guard waitForProcess(process, timeout: 6) else { return [] }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let html = String(data: data, encoding: .utf8) ?? ""
            let patterns = [
                #"(?:src|href)="([^"]+\.(?:js|css|woff2?|png|svg)(?:\?[^"]*)?)""#,
                #""url":"([^"]+)""#
            ]
            var urls: [URL] = []
            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
                let range = NSRange(html.startIndex..<html.endIndex, in: html)
                for match in regex.matches(in: html, range: range) {
                    guard match.numberOfRanges > 1,
                          let urlRange = Range(match.range(at: 1), in: html),
                          let url = URL(string: String(html[urlRange]), relativeTo: baseURL)?.absoluteURL,
                          !urls.contains(url) else {
                        continue
                    }
                    urls.append(url)
                }
            }
            return urls
        } catch {
            return []
        }
    }

    private static func timedDownload(baseURL: URL, duration: TimeInterval) -> (bytes: UInt64, duration: TimeInterval) {
        let urls = candidateURLs(baseURL: baseURL)
        let startedAt = Date()
        let repeatedURLs = (0..<48).map { urls[$0 % urls.count] }
        let bytes = curlParallelDownload(urls: repeatedURLs, duration: duration)
        return (bytes, Date().timeIntervalSince(startedAt))
    }

    private static func timedUpload(baseURL: URL, duration: TimeInterval) -> (bytes: UInt64, duration: TimeInterval) {
        let uploadURL = URL(string: "/api/auth/login", relativeTo: baseURL)?.absoluteURL ?? baseURL
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("networkwatch-router-upload.bin")
        if !FileManager.default.fileExists(atPath: tempURL.path) {
            try? Data(repeating: 0, count: 4 * 1024 * 1024).write(to: tempURL)
        }
        let deadline = Date().addingTimeInterval(duration)
        let startedAt = Date()
        var bytes: UInt64 = 0
        while Date() < deadline {
            let result = curlUploadOnce(url: uploadURL, fileURL: tempURL)
            bytes += result.bytes
            if result.bytes == 0 {
                break
            }
        }
        return (bytes, Date().timeIntervalSince(startedAt))
    }

    private static func curlParallelDownload(urls: [URL], duration: TimeInterval) -> UInt64 {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = [
            "--insecure",
            "--location",
            "--silent",
            "--show-error",
            "--parallel",
            "--parallel-immediate",
            "--parallel-max",
            "8",
            "--output",
            "/dev/null",
            "--max-time",
            "\(Int(duration.rounded()))",
            "--write-out",
            "size_download=%{size_download}\n"
        ] + urls.map(\.absoluteString)
        process.standardOutput = output
        process.standardError = output

        do {
            try process.run()
            guard waitForProcess(process, timeout: duration + 2) else { return 0 }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            return UInt64(parseMetrics("size_download", in: text).reduce(0, +))
        } catch {
            return 0
        }
    }

    private static func curlUploadOnce(url: URL, fileURL: URL) -> (bytes: UInt64, duration: TimeInterval) {
        let process = Process()
        let output = Pipe()
        let startedAt = Date()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/curl")
        process.arguments = [
            "--insecure",
            "--silent",
            "--show-error",
            "--output",
            "/dev/null",
            "--max-time",
            "5",
            "--request",
            "POST",
            "--header",
            "Content-Type: application/octet-stream",
            "--data-binary",
            "@\(fileURL.path)",
            "--write-out",
            "size_upload=%{size_upload}\ntime_total=%{time_total}\n",
            url.absoluteString
        ]
        process.standardOutput = output
        process.standardError = output

        do {
            try process.run()
            guard waitForProcess(process, timeout: 7) else {
                return (0, Date().timeIntervalSince(startedAt))
            }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            let bytes = UInt64(parseMetric("size_upload", in: text))
            let duration = max(parseMetric("time_total", in: text), Date().timeIntervalSince(startedAt), 0.001)
            return (bytes, duration)
        } catch {
            return (0, Date().timeIntervalSince(startedAt))
        }
    }

    @discardableResult
    private static func waitForProcess(_ process: Process, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if process.isRunning {
            process.terminate()
            Thread.sleep(forTimeInterval: 0.15)
            if process.isRunning {
                process.interrupt()
            }
            return false
        }
        return true
    }

    private static func parseMetric(_ name: String, in text: String) -> Double {
        parseMetrics(name, in: text).first ?? 0
    }

    private static func parseMetrics(_ name: String, in text: String) -> [Double] {
        var values: [Double] = []
        for line in text.split(separator: "\n") {
            let pieces = line.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2, pieces[0] == name {
                values.append(Double(pieces[1]) ?? 0)
            }
        }
        return values
    }

    private static func formatBytes(_ bytes: UInt64) -> String {
        let units = ["B", "KB", "MB", "GB"]
        var value = Double(bytes)
        var index = 0
        while value >= 1024, index < units.count - 1 {
            value /= 1024
            index += 1
        }
        return String(format: "%.1f %@", value, units[index])
    }
}

enum TracerouteRunner {
    static func run(host: String) async -> TracerouteResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let target = host.trimmingCharacters(in: .whitespacesAndNewlines)
                let startedAt = Date()
                guard !target.isEmpty else {
                    continuation.resume(
                        returning: TracerouteResult(
                            target: host,
                            startedAt: startedAt,
                            finishedAt: Date(),
                            exitCode: -1,
                            output: "",
                            errorMessage: "Traceroute target is empty"
                        )
                    )
                    return
                }

                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/traceroute")
                process.arguments = ["-m", "30", "-q", "1", "-w", "2", target]
                process.standardOutput = output
                process.standardError = output

                do {
                    try process.run()
                    process.waitUntilExit()
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    let errorMessage = process.terminationStatus == 0 ? nil : text.firstLineOrFallback("Traceroute exited with code \(process.terminationStatus)")
                    continuation.resume(
                        returning: TracerouteResult(
                            target: target,
                            startedAt: startedAt,
                            finishedAt: Date(),
                            exitCode: process.terminationStatus,
                            output: text.isEmpty ? "No traceroute output." : text,
                            errorMessage: errorMessage
                        )
                    )
                } catch {
                    continuation.resume(
                        returning: TracerouteResult(
                            target: target,
                            startedAt: startedAt,
                            finishedAt: Date(),
                            exitCode: -1,
                            output: "",
                            errorMessage: error.localizedDescription
                        )
                    )
                }
            }
        }
    }
}

enum HostResolver {
    static func resolve(host: String) async -> [String] {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else { return [] }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: resolveSync(host: trimmedHost))
            }
        }
    }

    private static func resolveSync(host: String) -> [String] {
        var hints = addrinfo(
            ai_flags: 0,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil
        )
        var results: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &results) == 0, let first = results else {
            return []
        }
        defer {
            freeaddrinfo(first)
        }

        var output: [String] = []
        var seen = Set<String>()
        var pointer: UnsafeMutablePointer<addrinfo>? = first
        while let current = pointer {
            if let address = current.pointee.ai_addr {
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let status = getnameinfo(
                    address,
                    current.pointee.ai_addrlen,
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if status == 0 {
                    let endIndex = hostBuffer.firstIndex(of: 0) ?? hostBuffer.count
                    let bytes = hostBuffer[..<endIndex].map { UInt8(bitPattern: $0) }
                    let value = String(decoding: bytes, as: UTF8.self)
                    if !value.isEmpty, !seen.contains(value) {
                        seen.insert(value)
                        output.append(value)
                    }
                }
            }
            pointer = current.pointee.ai_next
        }
        return output
    }
}

struct HTTPServerResponse {
    let status: String
    let contentType: String
    let body: String
}

struct HTTPServerRequest {
    let method: String
    let path: String
    let form: [String: String]
}

struct NetworkWatchPeer: Identifiable {
    let id: String
    var name: String
    var macStatus: String
    var macPing: String
    var macDownload: String
    var macUpload: String
    var routerStatus: String
    var routerLatency: String
    var routerDownload: String
    var routerUpload: String
    var lastSeen: Date

    var rows: [(String, String)] {
        [
            ("Mac", macStatus),
            ("Ping", macPing),
            ("Mac Down", macDownload),
            ("Mac Up", macUpload),
            ("Router", routerStatus),
            ("Router Ping", routerLatency),
            ("Router Down", routerDownload),
            ("Router Up", routerUpload)
        ]
    }
}

final class NetworkWatchPeerBrowser: @unchecked Sendable {
    private final class ResponseBuffer: @unchecked Sendable {
        var data = Data()
    }

    private let queue = DispatchQueue(label: "NetworkWatch.PeerBrowser")
    private let onUpdate: ([NetworkWatchPeer]) -> Void
    private var browser: NWBrowser?
    private var timer: DispatchSourceTimer?
    private var endpoints: [String: NWEndpoint] = [:]
    private var peers: [String: NetworkWatchPeer] = [:]

    init(onUpdate: @escaping ([NetworkWatchPeer]) -> Void) {
        self.onUpdate = onUpdate
    }

    func start() {
        let descriptor = NWBrowser.Descriptor.bonjour(type: networkWatchBonjourType, domain: nil)
        let browser = NWBrowser(for: descriptor, using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            self.queue.async {
                self.endpoints = Dictionary(uniqueKeysWithValues: results.compactMap { result in
                    guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                    return (name, result.endpoint)
                })
                self.refreshPeers()
            }
        }
        browser.start(queue: queue)
        self.browser = browser

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 2, repeating: 5)
        timer.setEventHandler { [weak self] in
            self?.refreshPeers()
        }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
        browser?.cancel()
        browser = nil
        endpoints = [:]
        peers = [:]
        onUpdate([])
    }

    private func refreshPeers() {
        for (name, endpoint) in endpoints {
            fetchStatus(name: name, endpoint: endpoint)
        }
    }

    private func fetchStatus(name: String, endpoint: NWEndpoint) {
        let connection = NWConnection(to: endpoint, using: .tcp)
        let buffer = ResponseBuffer()
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            if case .ready = state {
                let request = "GET /status.json HTTP/1.1\r\nHost: \(name)\r\nConnection: close\r\n\r\n"
                connection.send(content: Data(request.utf8), completion: .contentProcessed { _ in
                    self.receiveStatus(name: name, connection: connection, buffer: buffer)
                })
            }
        }
        connection.start(queue: queue)
    }

    private func receiveStatus(name: String, connection: NWConnection, buffer: ResponseBuffer) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if let data {
                buffer.data.append(data)
            }
            if isComplete || error != nil {
                self.updatePeer(name: name, data: buffer.data)
                connection.cancel()
            } else {
                self.receiveStatus(name: name, connection: connection, buffer: buffer)
            }
        }
    }

    private func updatePeer(name: String, data: Data) {
        guard let text = String(data: data, encoding: .utf8),
              let body = text.components(separatedBy: "\r\n\r\n").last,
              let bodyData = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              let mac = json["mac"] as? [String: Any],
              let router = json["router"] as? [String: Any] else { return }

        peers[name] = NetworkWatchPeer(
            id: name,
            name: name,
            macStatus: Self.string(mac["status"]),
            macPing: Self.string(mac["ping"]),
            macDownload: Self.string(mac["download"]),
            macUpload: Self.string(mac["upload"]),
            routerStatus: Self.string(router["wan"]),
            routerLatency: Self.string(router["latency"]),
            routerDownload: Self.string(router["download"]),
            routerUpload: Self.string(router["upload"]),
            lastSeen: Date()
        )
        let visiblePeers = peers.values
            .filter { Date().timeIntervalSince($0.lastSeen) < 20 }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        onUpdate(visiblePeers)
    }

    private static func string(_ value: Any?) -> String {
        if let value = value as? String, !value.isEmpty {
            return value
        }
        if let value = value as? NSNumber {
            return value.stringValue
        }
        return "n/a"
    }
}

final class LocalStatusWebServer: @unchecked Sendable {
    private let port: UInt16
    private let advertise: Bool
    private let responseProvider: (HTTPServerRequest) async -> HTTPServerResponse
    private let queue = DispatchQueue(label: "NetworkWatch.LocalWebServer")
    private var listener: NWListener?

    init(port: UInt16, advertise: Bool, responseProvider: @escaping (HTTPServerRequest) async -> HTTPServerResponse) {
        self.port = port
        self.advertise = advertise
        self.responseProvider = responseProvider
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(domain: "NetworkWatch.WebServer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Invalid port \(port)"])
        }
        let listener = try NWListener(using: parameters, on: endpointPort)
        if advertise {
            listener.service = NWListener.Service(
                name: Host.current().localizedName ?? "Network Watch",
                type: networkWatchBonjourType
            )
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection)
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else {
                connection.cancel()
                return
            }
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let parsedRequest = Self.parse(request)
            Task {
                let response = await self.responseProvider(parsedRequest)
                let bodyData = Data(response.body.utf8)
                let header = """
                HTTP/1.1 \(response.status)\r
                Content-Type: \(response.contentType)\r
                Content-Length: \(bodyData.count)\r
                Cache-Control: no-store\r
                Connection: close\r
                \r

                """
                var payload = Data(header.utf8)
                payload.append(bodyData)
                connection.send(content: payload, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
    }

    private static func parse(_ request: String) -> HTTPServerRequest {
        let firstLine = request.split(separator: "\n").first.map(String.init) ?? ""
        let pieces = firstLine.split(separator: " ").map(String.init)
        let method = pieces.first ?? "GET"
        let rawPath = pieces.count >= 2 ? pieces[1] : "/"
        let path = rawPath.split(separator: "?").first.map(String.init) ?? "/"
        let body = request.components(separatedBy: "\r\n\r\n").dropFirst().joined(separator: "\r\n\r\n")
        return HTTPServerRequest(method: method, path: path, form: parseForm(body))
    }

    private static func parseForm(_ body: String) -> [String: String] {
        var output: [String: String] = [:]
        for pair in body.split(separator: "&") {
            let pieces = pair.split(separator: "=", maxSplits: 1).map(String.init)
            guard pieces.count == 2 else { continue }
            output[percentDecode(pieces[0])] = percentDecode(pieces[1])
        }
        return output
    }

    private static func percentDecode(_ value: String) -> String {
        value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? value
    }
}

final class NetworkLogger {
    private let folder: URL
    private let samplesLog: URL
    private let errorsLog: URL
    private let outagesLog: URL
    private let eventsLog: URL
    private let speedTestsLog: URL
    private let traceroutesLog: URL
    private let pingTargetsLog: URL
    private let routerSamplesLog: URL
    private let routerSpeedTestsLog: URL
    private let routerClientsLog: URL
    private let routerDiagnosticsLog: URL
    private let routerClientTestsLog: URL
    private let everythingLog: URL
    private let formatter = ISO8601DateFormatter()

    init(folder: URL) {
        self.folder = folder
        samplesLog = folder.appendingPathComponent("network-samples.csv")
        errorsLog = folder.appendingPathComponent("errors.log")
        outagesLog = folder.appendingPathComponent("outages.log")
        eventsLog = folder.appendingPathComponent("events.log")
        speedTestsLog = folder.appendingPathComponent("speedtests.csv")
        traceroutesLog = folder.appendingPathComponent("traceroutes.log")
        pingTargetsLog = folder.appendingPathComponent("ping-targets.csv")
        routerSamplesLog = folder.appendingPathComponent("router-samples.csv")
        routerSpeedTestsLog = folder.appendingPathComponent("router-speedtests.csv")
        routerClientsLog = folder.appendingPathComponent("router-clients.csv")
        routerDiagnosticsLog = folder.appendingPathComponent("router-diagnostics.log")
        routerClientTestsLog = folder.appendingPathComponent("router-client-tests.csv")
        everythingLog = folder.appendingPathComponent("everything.log")
    }

    func start() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: samplesLog.path) {
                append("timestamp,ping_ms,download_bps,upload_bps,online,host,primary_online,verification_host\n", to: samplesLog)
            }
            if !FileManager.default.fileExists(atPath: speedTestsLog.path) {
                append("timestamp,direction,mbps,bytes_transferred,duration_seconds,connections,source,remote_ips,error\n", to: speedTestsLog)
            }
            if !FileManager.default.fileExists(atPath: pingTargetsLog.path) {
                append("timestamp,host,remote_ip,ping_ms,online,error\n", to: pingTargetsLog)
            }
            if !FileManager.default.fileExists(atPath: routerSamplesLog.path) {
                append("timestamp,site,wan_status,download_bps,upload_bps,latency_ms,clients,devices,cpu_percent,memory_percent,total_down_bytes,total_up_bytes,gateway,model,version,ip,mac\n", to: routerSamplesLog)
            }
            if !FileManager.default.fileExists(atPath: routerSpeedTestsLog.path) {
                append("timestamp,download_mbps,upload_mbps,latency_ms,status,server\n", to: routerSpeedTestsLog)
            }
            if !FileManager.default.fileExists(atPath: routerClientsLog.path) {
                append("timestamp,name,ip,mac,network,wired,download_bps,upload_bps,rx_bytes,tx_bytes\n", to: routerClientsLog)
            }
            if !FileManager.default.fileExists(atPath: routerClientTestsLog.path) {
                append("timestamp,host,ping_ms,download_mbps,upload_mbps,download_bytes,upload_bytes,duration_seconds,detail\n", to: routerClientTestsLog)
            }
            touch(errorsLog)
            touch(outagesLog)
            touch(eventsLog)
            touch(traceroutesLog)
            touch(routerDiagnosticsLog)
            touch(everythingLog)
            logEvent(kind: .info, source: .mac, message: "Network Watch started")
        } catch {
            NSLog("Network Watch could not create log folder: \(error.localizedDescription)")
        }
    }

    func logSample(_ sample: NetworkSample, host: String) {
        let ping = sample.pingMilliseconds.map { String(format: "%.2f", $0) } ?? ""
        let line = [
            formatter.string(from: sample.date),
            ping,
            String(Int(sample.downloadBytesPerSecond.rounded())),
            String(Int(sample.uploadBytesPerSecond.rounded())),
            sample.online ? "true" : "false",
            host,
            sample.primaryOnline ? "true" : "false",
            csv(sample.verificationHost ?? "")
        ].joined(separator: ",") + "\n"
        append(line, to: samplesLog)
        logEverything("sample host=\(host) ping_ms=\(ping.isEmpty ? "timeout" : ping) download_bps=\(Int(sample.downloadBytesPerSecond.rounded())) upload_bps=\(Int(sample.uploadBytesPerSecond.rounded())) online=\(sample.online) primary_online=\(sample.primaryOnline) verification_host=\(sample.verificationHost ?? "") full_download=\(sample.fullLoadActive) full_upload=\(sample.fullUploadActive)")
    }

    func logSpeedTest(_ result: SpeedTestResult) {
        let mbps = result.bytesPerSecond * 8 / 1_000_000
        let line = [
            formatter.string(from: result.date),
            result.direction.rawValue,
            String(format: "%.2f", mbps),
            String(result.bytesTransferred),
            String(format: "%.2f", result.duration),
            String(result.connectionCount),
            csv(result.sourceURL.absoluteString),
            csv(result.remoteAddresses.joined(separator: " ")),
            csv(result.errorMessage ?? "")
        ].joined(separator: ",") + "\n"
        append(line, to: speedTestsLog)
        logEverything("benchmark direction=\(result.direction.rawValue) mbps=\(String(format: "%.2f", mbps)) bytes=\(result.bytesTransferred) duration=\(String(format: "%.2f", result.duration)) source=\(result.sourceURL.absoluteString) remote_ips=\(result.remoteAddresses.joined(separator: " ")) error=\(result.errorMessage ?? "")")
    }

    func logUniFiSnapshot(_ snapshot: UniFiSnapshot, sample: UniFiSample) {
        let latency = sample.latencyMilliseconds.map { String(format: "%.2f", $0) } ?? ""
        let routerFields: [String] = [
            formatter.string(from: sample.date),
            csv(snapshot.siteName),
            csv(snapshot.wanStatus),
            String(Int(sample.downloadBytesPerSecond.rounded())),
            String(Int(sample.uploadBytesPerSecond.rounded())),
            latency,
            snapshot.clientCount.map(String.init) ?? "",
            snapshot.deviceCount.map(String.init) ?? "",
            snapshot.cpuPercent.map { String(format: "%.1f", $0) } ?? "",
            snapshot.memoryPercent.map { String(format: "%.1f", $0) } ?? "",
            snapshot.totalReceivedBytes.map(String.init) ?? "",
            snapshot.totalSentBytes.map(String.init) ?? "",
            csv(snapshot.gatewayName ?? ""),
            csv(snapshot.gatewayModel ?? ""),
            csv(snapshot.gatewayVersion ?? ""),
            csv(snapshot.gatewayIPAddress ?? ""),
            csv(snapshot.gatewayMAC ?? "")
        ]
        let line = routerFields.joined(separator: ",") + "\n"
        append(line, to: routerSamplesLog)

        if !snapshot.topClients.isEmpty {
            let timestamp = formatter.string(from: sample.date)
            let clientLines = snapshot.topClients.map { client -> String in
                let fields: [String] = [
                    timestamp,
                    csv(client.name),
                    csv(client.ipAddress ?? ""),
                    csv(client.macAddress ?? ""),
                    csv(client.network ?? ""),
                    client.isWired.map { $0 ? "true" : "false" } ?? "",
                    client.liveDownloadBytesPerSecond.map { String(Int($0.rounded())) } ?? "",
                    client.liveUploadBytesPerSecond.map { String(Int($0.rounded())) } ?? "",
                    client.receivedBytes.map(String.init) ?? "",
                    client.sentBytes.map(String.init) ?? ""
                ]
                return fields.joined(separator: ",")
            }.joined(separator: "\n")
            append(clientLines + "\n", to: routerClientsLog)
        }

        logEverything("router_sample site=\(snapshot.siteName) wan=\(snapshot.wanStatus) down_bps=\(Int(sample.downloadBytesPerSecond.rounded())) up_bps=\(Int(sample.uploadBytesPerSecond.rounded())) latency_ms=\(latency.isEmpty ? "n/a" : latency) clients=\(snapshot.clientCount.map(String.init) ?? "n/a") devices=\(snapshot.deviceCount.map(String.init) ?? "n/a") cpu=\(snapshot.cpuPercent.map { String(format: "%.1f", $0) } ?? "n/a") mem=\(snapshot.memoryPercent.map { String(format: "%.1f", $0) } ?? "n/a") gateway=\"\(snapshot.gatewayName ?? "")\"")
    }

    func logUniFiSpeedTest(_ speed: UniFiSpeedTest) {
        let speedLine = [
            formatter.string(from: speed.updatedAt),
            speed.downloadMbps.map { String(format: "%.2f", $0) } ?? "",
            speed.uploadMbps.map { String(format: "%.2f", $0) } ?? "",
            speed.latencyMilliseconds.map { String(format: "%.2f", $0) } ?? "",
            csv(speed.statusText),
            csv(speed.serverText ?? "")
        ].joined(separator: ",") + "\n"
        append(speedLine, to: routerSpeedTestsLog)
        logEverything("router_speedtest down_mbps=\(speed.downloadMbps.map { String(format: "%.2f", $0) } ?? "n/a") up_mbps=\(speed.uploadMbps.map { String(format: "%.2f", $0) } ?? "n/a") latency_ms=\(speed.latencyMilliseconds.map { String(format: "%.2f", $0) } ?? "n/a") status=\"\(speed.statusText)\" server=\"\(speed.serverText ?? "")\"")
    }

    func logUniFiDiagnostic(_ result: UniFiDiagnosticResult) {
        let header = """

        ===== router \(result.command.label.lowercased()) \(formatter.string(from: result.date)) =====
        target: \(result.target)
        output:
        """
        append(header + "\n\(result.output)\n", to: routerDiagnosticsLog)
        logEverything("router_diagnostic command=\(result.command.label.lowercased()) target=\(result.target)")
    }

    func logRouterClientTest(host: String, ping: PingResult, transfer: RouterClientTransferResult) {
        let fields = [
            formatter.string(from: Date()),
            csv(host),
            ping.milliseconds.map { String(format: "%.2f", $0) } ?? "",
            transfer.downloadMbps.map { String(format: "%.2f", $0) } ?? "",
            transfer.uploadMbps.map { String(format: "%.2f", $0) } ?? "",
            String(transfer.downloadBytes),
            String(transfer.uploadBytes),
            String(format: "%.2f", transfer.duration),
            csv(transfer.detail)
        ]
        append(fields.joined(separator: ",") + "\n", to: routerClientTestsLog)
        logEverything("router_client_test host=\(host) ping_ms=\(ping.milliseconds.map { String(format: "%.2f", $0) } ?? "timeout") download_mbps=\(transfer.downloadMbps.map { String(format: "%.2f", $0) } ?? "n/a") upload_mbps=\(transfer.uploadMbps.map { String(format: "%.2f", $0) } ?? "n/a") download_bytes=\(transfer.downloadBytes) upload_bytes=\(transfer.uploadBytes) detail=\"\(transfer.detail)\"")
    }

    func logPingTargets(_ probes: [PingTargetProbe]) {
        let timestamp = formatter.string(from: Date())
        let lines = probes.map { probe in
            [
                timestamp,
                csv(probe.host),
                csv(probe.result.remoteAddress ?? ""),
                probe.result.milliseconds.map { String(format: "%.2f", $0) } ?? "",
                probe.result.isOnline ? "true" : "false",
                csv(probe.result.errorMessage ?? "")
            ].joined(separator: ",")
        }.joined(separator: "\n")
        if !lines.isEmpty {
            append(lines + "\n", to: pingTargetsLog)
            let summary = probes.map { probe in
                let value = probe.result.milliseconds.map { String(format: "%.2fms", $0) } ?? "timeout"
                return "\(probe.host)=\(value)"
            }.joined(separator: " ")
            logEverything("ping_targets \(summary)")
        }
    }

    func logTraceroute(_ result: TracerouteResult) {
        let header = """

        ===== traceroute \(formatter.string(from: result.startedAt)) =====
        target: \(result.target)
        finished: \(formatter.string(from: result.finishedAt))
        exit_code: \(result.exitCode)
        error: \(result.errorMessage ?? "")
        output:
        """
        append(header + "\n\(result.output)\n", to: traceroutesLog)
        logEverything("traceroute target=\(result.target) exit_code=\(result.exitCode) error=\(result.errorMessage ?? "")")
    }

    func logError(_ message: String) {
        append("[\(formatter.string(from: Date()))] \(message)\n", to: errorsLog)
        logEverything("error \(message)")
    }

    func logOutage(_ message: String) {
        append("[\(formatter.string(from: Date()))] \(message)\n", to: outagesLog)
        logEverything("outage \(message)")
    }

    func logEvent(kind: NetworkEvent.Kind, source: NetworkEvent.Source, message: String) {
        append("[\(formatter.string(from: Date()))] \(source.label) \(kind): \(message)\n", to: eventsLog)
        logEverything("event source=\(source.label) kind=\(kind) message=\(message)")
    }

    func readLog(named name: String, maxBytes: Int) throws -> String {
        let url = logURL(named: name)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return ""
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer {
            try? handle.close()
        }
        let size = try handle.seekToEnd()
        let offset = size > UInt64(maxBytes) ? size - UInt64(maxBytes) : 0
        try handle.seek(toOffset: offset)
        let data = try handle.readToEnd() ?? Data()
        var text = String(decoding: data, as: UTF8.self)
        if offset > 0, let newline = text.firstIndex(of: "\n") {
            text = "Showing last \(maxBytes / 1024) KB\n" + text[text.index(after: newline)...]
        }
        return text
    }

    private func logURL(named name: String) -> URL {
        switch name {
        case "Router Samples":
            return routerSamplesLog
        case "Router Speed Tests":
            return routerSpeedTestsLog
        case "Router Clients":
            return routerClientsLog
        case "Router Diagnostics":
            return routerDiagnosticsLog
        case "Router Client Tests":
            return routerClientTestsLog
        case "Speed Tests":
            return speedTestsLog
        case "Ping Targets":
            return pingTargetsLog
        case "Traceroutes":
            return traceroutesLog
        case "Outages":
            return outagesLog
        case "Errors":
            return errorsLog
        case "Events":
            return eventsLog
        default:
            return everythingLog
        }
    }

    private func append(_ text: String, to url: URL) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let data = Data(text.utf8)
            if FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: url)
            }
        } catch {
            NSLog("Network Watch log write failed: \(error.localizedDescription)")
        }
    }

    private func touch(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
    }

    private func logEverything(_ message: String) {
        append("[\(formatter.string(from: Date()))] \(message)\n", to: everythingLog)
    }

    private func csv(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}

struct NotificationManager {
    static let shared = NotificationManager()

    private init() {}

    func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func alert(title: String, body: String, sound: Bool) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound {
            content.sound = .default
        }

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

func readInterfaceCounters() -> InterfaceCounters {
    var received: UInt64 = 0
    var sent: UInt64 = 0
    var addresses: UnsafeMutablePointer<ifaddrs>?

    guard getifaddrs(&addresses) == 0, let first = addresses else {
        return InterfaceCounters(date: Date(), receivedBytes: 0, sentBytes: 0)
    }

    defer {
        freeifaddrs(first)
    }

    var pointer: UnsafeMutablePointer<ifaddrs>? = first
    while let current = pointer {
        let interface = current.pointee
        if let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_LINK), (interface.ifa_flags & UInt32(IFF_LOOPBACK)) == 0 {
            if let rawData = interface.ifa_data {
                let data = rawData.assumingMemoryBound(to: if_data.self).pointee
                received += UInt64(data.ifi_ibytes)
                sent += UInt64(data.ifi_obytes)
            }
        }
        pointer = interface.ifa_next
    }

    return InterfaceCounters(date: Date(), receivedBytes: received, sentBytes: sent)
}

func primaryLANIPAddress() -> String? {
    var addresses: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&addresses) == 0, let first = addresses else {
        return nil
    }
    defer {
        freeifaddrs(first)
    }

    var candidates: [String] = []
    var pointer: UnsafeMutablePointer<ifaddrs>? = first
    while let current = pointer {
        let interface = current.pointee
        if let address = interface.ifa_addr,
           address.pointee.sa_family == UInt8(AF_INET),
           (interface.ifa_flags & UInt32(IFF_LOOPBACK)) == 0,
           (interface.ifa_flags & UInt32(IFF_UP)) != 0 {
            var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(
                address,
                socklen_t(address.pointee.sa_len),
                &hostBuffer,
                socklen_t(hostBuffer.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if status == 0 {
                let endIndex = hostBuffer.firstIndex(of: 0) ?? hostBuffer.count
                let value = String(decoding: hostBuffer[..<endIndex].map { UInt8(bitPattern: $0) }, as: UTF8.self)
                if !value.isEmpty, !value.hasPrefix("127.") {
                    candidates.append(value)
                }
            }
        }
        pointer = interface.ifa_next
    }

    return candidates.first { ip in
        ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || ip.range(of: #"^172\.(1[6-9]|2[0-9]|3[0-1])\."#, options: .regularExpression) != nil
    } ?? candidates.first
}

extension String {
    func firstLineOrFallback(_ fallback: String) -> String {
        split(separator: "\n").first.map(String.init) ?? fallback
    }

    func firstMeaningfulLine() -> String? {
        split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty && !$0.contains("=") }
    }
}
