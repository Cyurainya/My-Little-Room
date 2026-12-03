import AppKit
import UniformTypeIdentifiers

final class MusicCard: NSVisualEffectView {
    var onClose: (() -> Void)?
    var onHeightChange: ((CGFloat) -> Void)?
    private let client = MusicClient()
    private let player: RoomMusicPlayer
    private var timer: Timer?
    private var generation = UUID()
    private var reading = false
    private var active = false
    private var netEaseNeedsPermission = false
    private let ink = NSColor(calibratedRed: 1, green: 0.96, blue: 0.85, alpha: 1)
    private let mutedInk = NSColor(calibratedRed: 0.86, green: 0.82, blue: 0.70, alpha: 1)
    private let green = NSColor(calibratedRed: 0.22, green: 0.38, blue: 0.29, alpha: 1)
    private let source = NSSegmentedControl(labels: ["房间歌单", "网易云"], trackingMode: .selectOne, target: nil, action: nil)
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let artistLabel = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let toggleButton = NSButton()
    private let previousButton = NSButton()
    private let nextButton = NSButton()
    private let openButton = NSButton(title: "在网易云中选歌", target: nil, action: nil)
    private let addButton = NSButton(title: "添加音乐…", target: nil, action: nil)
    private let permissionButton = NSButton(title: "授权辅助功能", target: nil, action: nil)
    private let permissionActions = NSStackView()
    private let playlist = NSStackView()
    private let playlistScroll = NSScrollView()
    private let progress = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let elapsed = NSTextField(labelWithString: "0:00")
    private let total = NSTextField(labelWithString: "0:00")
    private let timeline = NSStackView()
    private var displayedTracks: [RoomTrack] = []
    private var displayedPath: String?
    private var isLocal: Bool { source.selectedSegment == 0 }

    init(player: RoomMusicPlayer = RoomMusicPlayer()) {
        self.player = player
        super.init(frame: .zero)
        material = .hudWindow
        blendingMode = .withinWindow
        state = .active
        appearance = NSAppearance(named: .darkAqua)
        wantsLayer = true
        layer?.cornerRadius = 22
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(calibratedRed: 0.93, green: 0.83, blue: 0.61, alpha: 0.35).cgColor
        let tint = NSView()
        tint.wantsLayer = true
        tint.layer?.backgroundColor = NSColor(calibratedRed: 0.22, green: 0.16, blue: 0.11, alpha: 0.53).cgColor
        tint.translatesAutoresizingMaskIntoConstraints = false
        addSubview(tint)
        NSLayoutConstraint.activate([
            tint.leadingAnchor.constraint(equalTo: leadingAnchor), tint.trailingAnchor.constraint(equalTo: trailingAnchor),
            tint.topAnchor.constraint(equalTo: topAnchor), tint.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
        let heading = NSTextField(labelWithString: "房间音乐")
        heading.font = .systemFont(ofSize: 15, weight: .semibold)
        heading.textColor = ink
        let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "关闭音乐卡片")!,
                             target: self, action: #selector(closeCard))
        close.isBordered = false
        close.contentTintColor = mutedInk
        close.setAccessibilityLabel("关闭音乐卡片")
        let header = NSStackView(views: [heading, NSView(), close])
        header.alignment = .centerY
        source.target = self
        source.action = #selector(changeSource)
        source.segmentStyle = .rounded
        source.selectedSegmentBezelColor = green
        source.selectedSegment = UserDefaults.standard.object(forKey: "roomMusicSource") as? Int == 1 ? 1 : 0
        source.setAccessibilityLabel("音乐来源")
        source.setWidth(155, forSegment: 0)
        source.setWidth(155, forSegment: 1)
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.maximumNumberOfLines = 2
        titleLabel.textColor = ink
        artistLabel.font = .systemFont(ofSize: 12)
        artistLabel.textColor = mutedInk
        artistLabel.maximumNumberOfLines = 2
        let labels = NSStackView(views: [titleLabel, artistLabel, statusLabel])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 6
        let record = MusicRecordView()
        record.translatesAutoresizingMaskIntoConstraints = false
        let nowPlaying = NSStackView(views: [record, labels])
        nowPlaying.alignment = .centerY
        nowPlaying.spacing = 16
        NSLayoutConstraint.activate([
            record.widthAnchor.constraint(equalToConstant: 74), record.heightAnchor.constraint(equalToConstant: 74),
            labels.widthAnchor.constraint(equalTo: nowPlaying.widthAnchor, constant: -90),
            titleLabel.widthAnchor.constraint(equalTo: labels.widthAnchor),
            artistLabel.widthAnchor.constraint(equalTo: labels.widthAnchor),
            statusLabel.widthAnchor.constraint(equalTo: labels.widthAnchor)
        ])
        progress.target = self
        progress.action = #selector(seek)
        progress.isContinuous = true
        progress.controlSize = .small
        progress.setAccessibilityLabel("播放进度")
        for label in [elapsed, total] {
            label.font = .monospacedDigitSystemFont(ofSize: 10, weight: .medium)
            label.textColor = mutedInk
        }
        timeline.setViews([elapsed, progress, total], in: .leading)
        timeline.alignment = .centerY
        timeline.spacing = 8
        progress.setContentHuggingPriority(.defaultLow, for: .horizontal)
        playlist.orientation = .vertical
        playlist.alignment = .leading
        playlist.spacing = 4
        playlist.translatesAutoresizingMaskIntoConstraints = false
        playlistScroll.drawsBackground = false
        playlistScroll.hasVerticalScroller = true
        playlistScroll.autohidesScrollers = true
        playlistScroll.documentView = playlist
        playlistScroll.borderType = .noBorder
        NSLayoutConstraint.activate([
            playlist.leadingAnchor.constraint(equalTo: playlistScroll.contentView.leadingAnchor),
            playlist.trailingAnchor.constraint(equalTo: playlistScroll.contentView.trailingAnchor),
            playlist.topAnchor.constraint(equalTo: playlistScroll.contentView.topAnchor)
        ])
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = mutedInk
        statusLabel.maximumNumberOfLines = 3
        configure(previousButton, symbol: "backward.end.fill", label: "上一首", action: #selector(previous))
        configure(toggleButton, symbol: "play.fill", label: "播放或暂停", action: #selector(toggle), primary: true)
        configure(nextButton, symbol: "forward.end.fill", label: "下一首", action: #selector(next))
        let controls = NSStackView(views: [NSView(), previousButton, toggleButton, nextButton, NSView()])
        controls.alignment = .centerY
        controls.spacing = 18
        controls.views[0].widthAnchor.constraint(equalTo: controls.views[4].widthAnchor).isActive = true
        for button in [openButton, addButton, permissionButton] {
            button.target = self
            button.bezelStyle = .rounded
            button.contentTintColor = ink
        }
        openButton.action = #selector(openMusic)
        addButton.action = #selector(addMusic)
        permissionButton.action = #selector(authorize)
        let locateButton = NSButton(title: "定位当前应用", target: self, action: #selector(locateApplication))
        locateButton.bezelStyle = .rounded
        permissionActions.setViews([permissionButton, locateButton], in: .leading)
        permissionActions.spacing = 8
        permissionActions.isHidden = true
        let footer = NSStackView(views: [addButton, openButton, NSView()])
        let content = NSStackView(views: [header, source, nowPlaying, timeline, playlistScroll,
                                        NSView(), controls, footer, permissionActions])
        content.orientation = .vertical
        content.alignment = .leading
        content.spacing = 14
        content.setCustomSpacing(20, after: source)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        let flexibleHeight = playlistScroll.heightAnchor.constraint(equalToConstant: 158)
        flexibleHeight.priority = .defaultHigh
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            content.topAnchor.constraint(equalTo: topAnchor, constant: 20),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -18),
            flexibleHeight
        ] + [header, source, nowPlaying, timeline, playlistScroll, controls, footer].map {
            $0.widthAnchor.constraint(equalTo: content.widthAnchor)
        })
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { timer?.invalidate() }

    private func configure(_ button: NSButton, symbol: String, label: String, action: Selector, primary: Bool = false) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.image = button.image?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: primary ? 19 : 14, weight: .semibold))
        button.setAccessibilityLabel(label)
        button.toolTip = label
        button.isBordered = false
        button.contentTintColor = primary ? .white : ink
        button.wantsLayer = true
        button.layer?.backgroundColor = primary ? green.cgColor : NSColor.white.withAlphaComponent(0.08).cgColor
        button.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        button.layer?.borderWidth = 1
        button.layer?.cornerRadius = primary ? 24 : 18
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: primary ? 48 : 36).isActive = true
        button.heightAnchor.constraint(equalTo: button.widthAnchor).isActive = true
    }

    func start() {
        stop()
        active = true
        player.onChange = { [weak self] in
            guard let self, self.active, self.isLocal else { return }
            self.updateLocalState(reloadList: true)
        }
        restartSource()
    }

    func stop() {
        active = false
        timer?.invalidate()
        timer = nil
        generation = UUID()
        reading = false
        player.onChange = nil
    }

    private func restartSource() {
        timer?.invalidate()
        generation = UUID()
        reading = false
        playlistScroll.isHidden = !isLocal
        timeline.isHidden = !isLocal
        addButton.isHidden = !isLocal
        openButton.isHidden = isLocal
        permissionActions.isHidden = true
        if isLocal { updateLocalState(reloadList: true) }
        else {
            apply(MusicSnapshot(message: "正在读取网易云播放状态…"))
            refresh()
        }
        let timer = Timer(timeInterval: isLocal ? 0.5 : 1.5, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.isLocal { self.updateLocalState(reloadList: false) }
            else { self.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func refresh() {
        guard active, !isLocal, !reading else { return }
        reading = true
        let request = generation
        client.read { [weak self] snapshot in
            guard let self, self.active, request == self.generation, !self.isLocal else { return }
            self.reading = false
            self.apply(snapshot)
        }
    }

    private func apply(_ snapshot: MusicSnapshot) {
        netEaseNeedsPermission = snapshot.needsPermission
        titleLabel.stringValue = snapshot.title ?? "网易云音乐"
        artistLabel.stringValue = ""
        let playback = snapshot.isPlaying.map { $0 ? "正在播放" : "已暂停" } ?? "播放状态未知"
        statusLabel.stringValue = [playback, snapshot.message].compactMap { $0 }.joined(separator: "\n")
        permissionActions.isHidden = !snapshot.needsPermission
        previousButton.isEnabled = snapshot.canControl || snapshot.needsPermission
        toggleButton.isEnabled = snapshot.canControl || snapshot.needsPermission
        nextButton.isEnabled = snapshot.canControl || snapshot.needsPermission
        toggleButton.image = NSImage(systemSymbolName: snapshot.isPlaying == true ? "pause.fill" : "play.fill", accessibilityDescription: "播放或暂停")
        onHeightChange?(snapshot.needsPermission ? 430 : 360)
    }

    private func updateLocalState(reloadList: Bool) {
        playlistScroll.isHidden = player.tracks.isEmpty
        timeline.isHidden = player.tracks.isEmpty
        titleLabel.stringValue = player.currentTrack?.title ?? "放一首圣诞音乐"
        artistLabel.stringValue = player.tracks.isEmpty ? "添加喜欢的歌曲或纯音乐" : player.currentTrack?.artist ?? "房间歌单 · \(player.tracks.count) 首"
        statusLabel.stringValue = player.message ?? (player.tracks.isEmpty ? "支持 MP3、M4A、WAV，可一次添加多首。" : player.isPlaying ? "正在播放" : "已暂停")
        previousButton.isEnabled = !player.tracks.isEmpty
        nextButton.isEnabled = !player.tracks.isEmpty
        toggleButton.isEnabled = !player.tracks.isEmpty && !reading
        progress.isEnabled = player.duration > 0
        toggleButton.image = NSImage(systemSymbolName: player.isPlaying ? "pause.fill" : "play.fill", accessibilityDescription: "播放或暂停")
        elapsed.stringValue = Self.time(player.currentTime)
        total.stringValue = Self.time(player.duration)
        if NSEvent.pressedMouseButtons == 0 { progress.doubleValue = player.duration > 0 ? player.currentTime / player.duration : 0 }
        onHeightChange?(player.tracks.isEmpty ? 340 : 530)
        guard reloadList, displayedTracks != player.tracks || displayedPath != player.currentPath else { return }
        displayedTracks = player.tracks
        displayedPath = player.currentPath
        playlist.views.forEach { playlist.removeArrangedSubview($0); $0.removeFromSuperview() }
        for (index, track) in player.tracks.enumerated() {
            let button = MusicTrackButton(track: track, selected: track.path == player.currentPath,
                                          target: self, action: #selector(selectTrack(_:)))
            button.tag = index
            button.toolTip = [track.title, track.artist].compactMap { $0 }.joined(separator: " · ")
            button.heightAnchor.constraint(equalToConstant: 46).isActive = true
            playlist.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo: playlist.widthAnchor).isActive = true
        }
    }

    private static func time(_ seconds: TimeInterval) -> String {
        let value = seconds.isFinite ? max(Int(seconds), 0) : 0
        return String(format: "%d:%02d", value / 60, value % 60)
    }

    private func command(_ command: MusicCommand) {
        if netEaseNeedsPermission {
            MusicClient.requestPermission()
            return
        }
        player.pause()
        generation = UUID()
        reading = true
        let request = generation
        apply(MusicSnapshot(message: "正在向网易云音乐发送指令…"))
        client.perform(command) { [weak self] snapshot in
            guard let self, self.active, request == self.generation, !self.isLocal else { return }
            self.reading = false
            self.apply(snapshot)
        }
    }

    private func playLocal(path: String? = nil) {
        guard !reading else { return }
        reading = true
        let request = generation
        client.perform(.pause) { [weak self] _ in
            guard let self, self.active, self.isLocal, request == self.generation else { return }
            self.reading = false
            self.player.play(path: path)
        }
        updateLocalState(reloadList: false)
    }

    @objc private func changeSource() {
        UserDefaults.standard.set(source.selectedSegment, forKey: "roomMusicSource")
        restartSource()
    }
    @objc private func closeCard() { onClose?() }
    private func stepLocal(_ offset: Int) {
        guard !player.tracks.isEmpty else { return }
        let index = player.tracks.firstIndex { $0.path == player.currentPath } ?? 0
        let next = (index + offset + player.tracks.count) % player.tracks.count
        playLocal(path: player.tracks[next].path)
    }

    @objc private func previous() { if isLocal { stepLocal(-1) } else { command(.previous) } }
    @objc private func toggle() {
        if isLocal { if player.isPlaying { player.pause() } else { playLocal() } }
        else { command(.toggle) }
    }
    @objc private func next() { if isLocal { stepLocal(1) } else { command(.next) } }
    @objc private func selectTrack(_ sender: NSButton) {
        guard player.tracks.indices.contains(sender.tag) else { return }
        playLocal(path: player.tracks[sender.tag].path)
    }
    @objc private func seek() { player.seek(to: progress.doubleValue) }
    @objc private func authorize() { MusicClient.requestPermission() }
    @objc private func locateApplication() { NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL]) }
    @objc private func addMusic() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio]
        panel.prompt = "添加到房间歌单"
        guard panel.runModal() == .OK else { return }
        addButton.isEnabled = false
        player.add(panel.urls) { [weak self] latestAddedPath in
            guard let self else { return }
            self.addButton.isEnabled = true
            guard let latestAddedPath, self.active, self.isLocal else { return }
            self.generation = UUID()
            let request = self.generation
            self.reading = true
            self.updateLocalState(reloadList: true)
            self.client.perform(.pause) { [weak self] _ in
                guard let self, self.active, self.isLocal, request == self.generation else { return }
                self.reading = false
                self.player.play(path: latestAddedPath)
                self.updateLocalState(reloadList: true)
            }
        }
    }
    @objc private func openMusic() {
        MusicClient.openApplication { [weak self] error in
            if let error { self?.apply(MusicSnapshot(message: error)) }
            else { self?.refresh() }
        }
    }
}
