import AppKit
import SwiftUI

@main
struct SoyesApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
        } label: {
            MenuBarLabel()
        }
        .menuBarExtraStyle(.window)
    }
}

private struct MenuBarLabel: View {
    @ObservedObject private var model = PipeModel.shared

    var body: some View {
        Image(systemName: model.menuIcon)
            .accessibilityLabel(model.isOn ? "Soyes, streaming" : "Soyes")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.global(qos: .userInitiated).async {
            Capture.requestAccess()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard PipeModel.shared.needsCleanup else { return .terminateNow }
        PipeModel.shared.stopForQuit {
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

// MARK: - Menu bar panel

/// A Control Center–style panel: a header with the main switch, then the source,
/// volume, the speakers as a multi-select list, and footer commands.
struct MenuBarView: View {
    @ObservedObject private var model = PipeModel.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            section("Now Playing") {
                HStack(spacing: 10) {
                    Group {
                        if let artwork = model.artwork {
                            Image(nsImage: artwork)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fill)
                        } else {
                            Image(systemName: "music.note")
                                .font(.system(size: 18))
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.quaternary)
                        }
                    }
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 1) {
                        Text(nowPlayingTitle)
                            .font(.body.weight(.semibold))
                            .lineLimit(2)
                        if !model.trackArtist.isEmpty {
                            Text(model.trackArtist)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .help(trackLine)

                    Spacer(minLength: 4)

                    Button {
                        model.toggleSourcePlayback()
                    } label: {
                        Image(systemName: model.sourceIsPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 13))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(.quaternary))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.selectedApp == nil)
                    .accessibilityLabel(model.sourceIsPlaying ? "Pause" : "Play")
                    .help(model.sourceIsPlaying ? "Pause" : "Play")
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)

                AppPicker(
                    apps: model.apps,
                    selection: model.appID,
                    onSelect: { model.setApp($0) }
                )
                .padding(.horizontal, 8)
            }

            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                Slider(value: $model.volume, in: 0...100) {
                    Text("Volume")
                } onEditingChanged: { _ in
                    model.commitVolume()
                }
                .labelsHidden()
                .onChange(of: model.volume) { model.commitVolume() }
                Image(systemName: "speaker.wave.3.fill")
            }
            .foregroundStyle(.secondary)
            .disabled(model.selectedIDs.isEmpty)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            section {
                if model.speakers.isEmpty {
                    Text(model.isDiscovering ? "Looking for speakers…" : "No speakers found")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                ForEach(model.speakers) { speaker in
                    SpeakerRow(
                        name: speaker.name,
                        isSelected: model.selectedIDs.contains(speaker.id)
                    ) {
                        model.toggleSpeaker(speaker.id)
                    }
                }
            }

            Divider().padding(.horizontal, 14)

            VStack(spacing: 0) {
                HStack {
                    Text("Format")
                    Spacer()
                    Picker("Format", selection: Binding(
                        get: { model.streamFormat },
                        set: { model.setStreamFormat($0) }
                    )) {
                        ForEach(StreamFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 2)

                Button {
                    NSApp.terminate(nil)
                } label: {
                    HStack {
                        Text("Quit Soyes")
                        Spacer()
                        Text("⌘Q").foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(PanelRowStyle())
                .keyboardShortcut("q")
            }
            .padding(6)
        }
        .frame(width: 300)
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            model.refreshSourcePlayback()
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            model.loadVolume()
        }
        .onAppear {
            model.refresh()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Soyes")
                    .font(.headline)
                if let detail = model.errorText ?? model.statusText {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(model.errorText == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
                        .lineLimit(2)
                        .onTapGesture { model.errorText = nil }
                }
            }
            Spacer(minLength: 8)
            Toggle("Stream", isOn: Binding(
                get: { model.isOn },
                set: { model.setStreaming($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .disabled(!model.canStream)
            .accessibilityLabel("Stream")
        }
    }

    private var trackLine: String {
        [model.trackTitle, model.trackArtist, model.trackAlbum].filter { !$0.isEmpty }.joined(separator: " — ")
    }

    private var nowPlayingTitle: String {
        if !model.trackTitle.isEmpty { return model.trackTitle }
        return model.selectedApp?.name ?? "Nothing playing"
    }

    private func section<Content: View>(_ title: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 2)
            }
            content()
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
    }
}

private struct AppPicker: NSViewRepresentable {
    let apps: [AudioApp]
    let selection: pid_t?
    let onSelect: (pid_t?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelect: onSelect) }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.target = context.coordinator
        button.action = #selector(Coordinator.changed(_:))
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        context.coordinator.onSelect = onSelect
        let titles = apps.isEmpty ? ["No Apps Playing Audio"] : apps.map(\.name)
        let tags = apps.isEmpty ? [0] : apps.map { Int($0.id) }
        if button.itemTitles != titles || button.itemArray.map(\.tag) != tags {
            button.removeAllItems()
            for (title, tag) in zip(titles, tags) {
                button.addItem(withTitle: title)
                button.lastItem?.tag = tag
            }
        }
        button.isEnabled = !apps.isEmpty
        if let selection, let index = apps.firstIndex(where: { $0.id == selection }) {
            button.selectItem(at: index)
        } else if !titles.isEmpty {
            button.selectItem(at: 0)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let fitting = nsView.fittingSize
        return CGSize(width: proposal.width ?? fitting.width, height: fitting.height)
    }

    final class Coordinator: NSObject {
        var onSelect: (pid_t?) -> Void
        init(onSelect: @escaping (pid_t?) -> Void) { self.onSelect = onSelect }

        @objc func changed(_ sender: NSPopUpButton) {
            guard let item = sender.selectedItem, item.tag != 0 else { return }
            onSelect(pid_t(item.tag))
        }
    }
}

private struct SpeakerRow: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "hifispeaker.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
                Text(name)
                    .lineLimit(1)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(PanelRowStyle(vertical: 3))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A full-width row that highlights on hover, like the rows in Control Center.
private struct PanelRowStyle: ButtonStyle {
    var vertical: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration, vertical: vertical)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        let vertical: CGFloat
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, vertical)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.quaternary)
                        .opacity(isEnabled && (hovering || configuration.isPressed) ? 1 : 0)
                )
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.5)
                .onHover { hovering = $0 }
        }
    }
}

// MARK: - Model

@MainActor
final class PipeModel: ObservableObject {
    static let shared = PipeModel()

    @Published var speakers: [FoundSpeaker] = []
    @Published var apps: [AudioApp] = []
    @Published var selectedIDs: Set<String> = []
    @Published var appID: pid_t?
    @Published var isOn = false
    @Published var streamFormat: StreamFormat = .wav
    @Published var isBusy = false
    @Published var isDiscovering = false
    @Published var errorText: String?
    @Published var volume = 20.0
    @Published var sourceIsPlaying = false
    @Published var linkState: LinkState = .searching
    @Published var trackTitle = ""
    @Published var trackArtist = ""
    @Published var trackAlbum = ""
    @Published var artwork: NSImage?
    private var volumeLoad = 0
    private var checkingVolume = false
    private var lastSentVolume: Int?
    private var pendingVolume: DispatchWorkItem?
    private var checkingSource = false
    private var toggles = 0
    private var busyCount = 0
    /// Bumped by every capture start and by stop; only the newest start may become the session.
    private var startGeneration = 0

    /// Every change to the link or the capture session runs here, in order,
    /// so a slow speaker never races a later click.
    private let work = DispatchQueue(label: "soyes.model", qos: .userInitiated)
    private var link: SpeakerLink?
    private var session: StreamSession?
    var needsCleanup: Bool { link != nil || session != nil }

    init() {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "streamFormat"), let format = StreamFormat(rawValue: raw) {
            streamFormat = format
        }
        let names = defaults.dictionary(forKey: "speakerNames") as? [String: String] ?? [:]
        var hosts = defaults.stringArray(forKey: "speakerHosts")
        if hosts == nil, let host = defaults.string(forKey: "speakerHost") {
            hosts = [host] + (defaults.stringArray(forKey: "groupHosts") ?? [])
        }
        let saved = hosts ?? []
        let legacyName = defaults.string(forKey: "speakerName")
        speakers = saved.map { host in
            FoundSpeaker(name: names[host] ?? (host == saved.first ? legacyName : nil) ?? host, host: host)
        }
        selectedIDs = Set(saved)
        Task { @MainActor in
            self.applySpeakers()
            self.refresh()
        }
    }

    var menuIcon: String {
        guard isOn else { return "hifispeaker" }
        return selectedIDs.count > 1 ? "hifispeaker.2.fill" : "hifispeaker.fill"
    }

    var canStream: Bool {
        isOn || (!isBusy && !selectedIDs.isEmpty && selectedApp != nil)
    }

    var statusText: String? {
        if selectedIDs.isEmpty { return "Choose a speaker" }
        if selectedApp == nil { return apps.isEmpty ? "No apps playing audio" : "Choose an app" }
        guard isOn, linkState != .connected else { return nil }
        return linkState.title
    }

    var selectedApp: AudioApp? {
        apps.first { $0.id == appID }
    }

    /// The speaker that receives the stream; the other selected speakers join its group.
    /// It stays the same while it is selected, so adding or removing others never
    /// interrupts playback.
    private var coordinator: FoundSpeaker? {
        if let current = link?.selected, selectedIDs.contains(current.id) { return current }
        return speakers.first { selectedIDs.contains($0.id) }
    }

    private var selectedSpeakers: [FoundSpeaker] {
        guard let lead = coordinator else { return [] }
        return [lead] + speakers.filter { selectedIDs.contains($0.id) && $0.id != lead.id }
    }

    func toggleSpeaker(_ id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
        applySpeakers()
        loadVolume()
    }

    private func persistSpeakers() {
        let defaults = UserDefaults.standard
        let chosen = selectedSpeakers
        defaults.set(chosen.map(\.host), forKey: "speakerHosts")
        var names = defaults.dictionary(forKey: "speakerNames") as? [String: String] ?? [:]
        for speaker in chosen { names[speaker.host] = speaker.name }
        defaults.set(names, forKey: "speakerNames")
    }

    /// Brings the link in line with the selection. Keeps the current link when its
    /// speaker is still selected and only regroups the others; otherwise moves the
    /// stream to a new lead speaker, restarting capture if it was on.
    private func applySpeakers() {
        persistSpeakers()
        let chosen = selectedSpeakers
        guard let lead = chosen.first else {
            let oldSession = session
            let oldLink = link
            session = nil
            link = nil
            isOn = false
            startGeneration += 1
            linkState = .searching
            applyNowPlaying(nil)
            work.async {
                oldSession?.stop()
                oldLink?.close()
            }
            return
        }
        // Other speakers only join while streaming, so an idle Soyes never holds them.
        let members = isOn ? Array(chosen.dropFirst()) : []
        if let link, link.selected.id == lead.id {
            link.setMembers(members)
            return
        }
        let oldSession = session
        let oldLink = link
        let next = makeLink(lead, members: members)
        link = next
        session = nil
        let app = isOn ? selectedApp : nil
        if isOn && app == nil { isOn = false }
        let generation = app == nil ? 0 : nextStart()
        work.async {
            oldSession?.stop()
            oldLink?.close()
            next.open()
            guard let app else { return }
            let result = Self.startSession(link: next, app: app)
            DispatchQueue.main.async {
                self.adopt(result, link: next, generation: generation)
            }
        }
    }

    private func makeLink(_ speaker: FoundSpeaker, members: [FoundSpeaker]) -> SpeakerLink {
        let next = SpeakerLink(speaker: speaker, format: streamFormat, group: members)
        next.onState = { [weak self, weak next] state in
            DispatchQueue.main.async {
                guard let self, let next, self.link === next else { return }
                self.linkState = state
            }
        }
        next.onInfo = { [weak self, weak next] info in
            DispatchQueue.main.async {
                guard let self, let next, self.link === next else { return }
                self.applyNowPlaying(info)
            }
        }
        next.onError = { [weak self] message in
            DispatchQueue.main.async { self?.errorText = message }
        }
        next.onTakeover = { [weak self, weak next] in
            DispatchQueue.main.async {
                guard let self, let next, self.link === next, self.isOn else { return }
                self.stop()
            }
        }
        applyNowPlaying(nil)
        linkState = .searching
        return next
    }

    private func applyNowPlaying(_ info: NowPlaying?) {
        trackTitle = info?.title ?? ""
        trackArtist = info?.artist ?? ""
        trackAlbum = info?.album ?? ""
        artwork = info.flatMap { $0.artwork.isEmpty ? nil : NSImage(data: $0.artwork) }
    }

    func refresh() {
        refreshApps()
        refreshSpeakers()
    }

    private func refreshApps() {
        DispatchQueue.global(qos: .userInitiated).async {
            let apps = AudioApps.list().filter { !$0.name.hasPrefix("pid ") }
            DispatchQueue.main.async {
                let previousApp = self.appID
                self.apps = apps
                if let previousApp, apps.contains(where: { $0.id == previousApp }) {
                    return
                }
                if self.isOn, previousApp != nil {
                    // The streamed app left the list; leave the stream alone until the user changes it.
                    return
                }
                let saved = UserDefaults.standard.string(forKey: "appBundleID") ?? ""
                self.appID = apps.first { !saved.isEmpty && $0.bundleID == saved }?.id
                    ?? apps.first { $0.bundleID == "com.apple.Music" || $0.name.caseInsensitiveCompare("Music") == .orderedSame }?.id
                    ?? apps.first { $0.outputRunning }?.id
                    ?? apps.first?.id
                self.refreshSourcePlayback()
            }
        }
    }

    private func refreshSpeakers() {
        guard !isDiscovering else { return }
        isDiscovering = true
        let known = selectedSpeakers.map(\.host) + speakers.map(\.host)
        DispatchQueue.global(qos: .userInitiated).async {
            let found = discoverSpeakers(known: known)
            DispatchQueue.main.async {
                self.isDiscovering = false
                // A failed lookup keeps the current list instead of wiping the selection.
                guard let found, !found.isEmpty else { return }
                let before = self.selectedIDs
                self.speakers = found
                var kept = before.filter { id in found.contains { $0.id == id } }
                if before.isEmpty, let first = found.first { kept = [first.id] }
                self.selectedIDs = kept
                self.applySpeakers()
                self.loadVolume()
            }
        }
    }

    func loadVolume() {
        guard let host = coordinator?.host, !checkingVolume else { return }
        checkingVolume = true
        volumeLoad += 1
        let request = volumeLoad
        let grouped = isOn && selectedIDs.count > 1
        DispatchQueue.global(qos: .userInitiated).async {
            let speaker = SonosSpeaker(host: host)
            let level = grouped ? (try? speaker.groupVolume()) ?? (try? speaker.volume()) : (try? speaker.volume())
            DispatchQueue.main.async {
                self.checkingVolume = false
                guard self.coordinator?.host == host else {
                    self.loadVolume()
                    return
                }
                guard self.volumeLoad == request, let level, level != Int(self.volume.rounded()) else { return }
                self.lastSentVolume = level
                self.volume = Double(level)
            }
        }
    }

    func commitVolume() {
        let hosts = selectedSpeakers.map(\.host)
        guard !hosts.isEmpty else { return }
        let level = Int(volume.rounded())
        guard level != lastSentVolume else { return }
        volumeLoad += 1
        lastSentVolume = level
        let grouped = isOn && hosts.count > 1
        pendingVolume?.cancel()
        let work = DispatchWorkItem {
            if grouped, let lead = hosts.first, (try? SonosSpeaker(host: lead).setGroupVolume(level)) != nil {
                return
            }
            for host in hosts {
                try? SonosSpeaker(host: host).setVolume(level)
            }
        }
        pendingVolume = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    func refreshSourcePlayback() {
        guard let app = selectedApp else {
            sourceIsPlaying = false
            return
        }
        guard !checkingSource else { return }
        checkingSource = true
        let toggle = toggles
        DispatchQueue.global(qos: .userInitiated).async {
            let playing = SourcePlayback.isPlaying(app)
            DispatchQueue.main.async {
                self.checkingSource = false
                guard self.toggles == toggle, self.appID == app.id else { return }
                self.sourceIsPlaying = playing
            }
        }
    }

    func toggleSourcePlayback() {
        guard let app = selectedApp else { return }
        let playing = sourceIsPlaying
        sourceIsPlaying = !playing
        toggles += 1
        if session != nil {
            if playing {
                link?.pause()
            } else {
                link?.cue()
            }
        }
        SourcePlayback.setPlaying(!playing, app: app)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            self.refreshSourcePlayback()
        }
    }

    /// Switches the captured app. While streaming, the capture moves to the new
    /// app and the speakers keep playing.
    func setApp(_ id: pid_t?) {
        guard id != appID, let app = apps.first(where: { $0.id == id }) else { return }
        appID = id
        UserDefaults.standard.set(app.bundleID, forKey: "appBundleID")
        sourceIsPlaying = false
        refreshSourcePlayback()
        guard isOn, let link else { return }
        let old = session
        session = nil
        let generation = nextStart()
        work.async {
            old?.stop()
            let result = Self.startSession(link: link, app: app)
            DispatchQueue.main.async {
                self.adopt(result, link: link, generation: generation)
            }
        }
    }

    nonisolated private static func startSession(link: SpeakerLink, app: AudioApp) -> Result<StreamSession, Error> {
        let session = StreamSession(link: link)
        do {
            try session.start(app: app)
            return .success(session)
        } catch {
            session.stop()
            return .failure(error)
        }
    }

    /// Keeps a session that finished starting only if it is the newest start and
    /// still matches what the user wants; they may have stopped, switched apps, or
    /// changed speakers meanwhile.
    private func adopt(_ result: Result<StreamSession, Error>, link: SpeakerLink, generation: Int) {
        defer { endBusy() }
        let current = generation == startGeneration && isOn && self.link === link
        switch result {
        case .success(let started):
            if current {
                let replaced = session
                session = started
                if let replaced { work.async { replaced.stop() } }
            } else {
                work.async { started.stop() }
            }
        case .failure(let error):
            guard current else { return }
            isOn = false
            errorText = error.localizedDescription
        }
    }

    private func nextStart() -> Int {
        startGeneration += 1
        busyCount += 1
        isBusy = true
        return startGeneration
    }

    private func endBusy() {
        busyCount = max(0, busyCount - 1)
        isBusy = busyCount > 0
    }

    func setStreamFormat(_ format: StreamFormat) {
        guard format != streamFormat else { return }
        streamFormat = format
        UserDefaults.standard.set(format.rawValue, forKey: "streamFormat")
        link?.setFormat(format)
    }

    func setStreaming(_ on: Bool) {
        if !on {
            stop()
            return
        }
        guard !isOn, !isBusy else { return }
        if link == nil { applySpeakers() }
        guard let link, let app = selectedApp else { return }
        isOn = true
        link.setMembers(Array(selectedSpeakers.dropFirst()))
        let generation = nextStart()
        work.async {
            let result = Self.startSession(link: link, app: app)
            DispatchQueue.main.async {
                self.adopt(result, link: link, generation: generation)
            }
        }
    }

    func stop() {
        let session = session
        self.session = nil
        isOn = false
        startGeneration += 1
        link?.setMembers([])
        work.async {
            session?.stop()
        }
    }

    func stopForQuit(_ completion: @escaping () -> Void) {
        let session = session
        let link = link
        self.session = nil
        self.link = nil
        isOn = false
        startGeneration += 1
        work.async {
            session?.stop()
            link?.close()
            DispatchQueue.main.async(execute: completion)
        }
    }
}
