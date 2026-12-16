import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: BrewModel?
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model?.busy == true else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Homebrew is still running"
        alert.informativeText = "Use Stop in KegPilot and wait for the command to finish before quitting."
        alert.addButton(withTitle: "Keep Running")
        alert.runModal()
        return .terminateCancel
    }
}

enum AppInfo {
    /// Marketing version (CFBundleShortVersionString), with build number when available.
    static var versionString: String {
        let info = Bundle.main.infoDictionary
        // Display-only sentinel; never shown for a real build (the plist always carries the key).
        // Avoids a hardcoded version literal that would need bumping every release.
        let short = info?["CFBundleShortVersionString"] as? String ?? "unknown"
        if let build = info?["CFBundleVersion"] as? String, !build.isEmpty {
            return "Version \(short) (\(build))"
        }
        return "Version \(short)"
    }
}

enum BrandImages {
    static let lightIcon = load("AppIconLight")
    static let darkIcon = load("AppIconDark")
    static func load(_ name: String) -> NSImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return NSImage(size: NSSize(width: 48, height: 48)) }
        return image
    }
    static func icon(dark: Bool) -> NSImage { dark ? darkIcon : lightIcon }

    static let appIcon: NSImage = {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return NSImage(size: NSSize(width: 48, height: 48)) }
        return image
    }()
    static let menuBar: NSImage = {
        guard let url = Bundle.main.url(forResource: "MenuBarTemplate", withExtension: "png"),
              let image = NSImage(contentsOf: url) else {
            return NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: "KegPilot")!
        }
        if let retinaURL = Bundle.main.url(forResource: "MenuBarTemplate@2x", withExtension: "png"),
           let data = try? Data(contentsOf: retinaURL),
           let retina = NSBitmapImageRep(data: data) {
            retina.size = NSSize(width: 18, height: 18)
            image.addRepresentation(retina)
        }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()

    /// The menu-bar glyph, optionally badged with a small dot in the top-right when updates are
    /// pending. When `count == 0` (and not running) we return the plain template image so the OS
    /// tints it for light/dark menu bars as usual. When there's a badge we must draw in color (a
    /// template image can't carry a colored dot), so the result is a non-template composite: the
    /// base glyph is drawn as a filled template using the current control text color so it still
    /// looks native, then a red dot is stamped on top.
    static func menuBarBadged(count: Int, running: Bool) -> NSImage {
        guard count > 0, !running else { return menuBar }
        let size = NSSize(width: 18, height: 18)
        let composite = NSImage(size: size)
        composite.lockFocus()
        // Draw the base glyph tinted to the menu-bar text color so it matches native template look.
        let tint = NSColor.controlTextColor
        if let tinted = menuBar.copy() as? NSImage {
            tinted.isTemplate = false
            tinted.lockFocus()
            tint.set()
            NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
            tinted.unlockFocus()
            tinted.draw(in: NSRect(origin: .zero, size: size))
        } else {
            menuBar.draw(in: NSRect(origin: .zero, size: size))
        }
        // Red dot in the top-right corner.
        let dotDiameter: CGFloat = 7
        let dotRect = NSRect(x: size.width - dotDiameter, y: size.height - dotDiameter,
                             width: dotDiameter, height: dotDiameter)
        NSColor(calibratedRed: 1.0, green: 0.231, blue: 0.188, alpha: 1).setFill()  // #ff3b30 (system red)
        NSBezierPath(ovalIn: dotRect).fill()
        composite.unlockFocus()
        composite.isTemplate = false  // keep the red dot in color
        return composite
    }
}

@main struct KegPilotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = BrewModel()
    var body: some Scene {
        MenuBarExtra {
            Dashboard(model: model)
                .preferredColorScheme(model.preferredScheme)
                .onAppear { delegate.model = model; model.applyAppearance(); model.startBackgroundUpdateChecks() }
        } label: {
            Label {
                Text(menuBarTitle)
            } icon: {
                Image(nsImage: BrandImages.menuBarBadged(count: model.updateCount, running: model.busy))
            }
        }.menuBarExtraStyle(.window)
    }

    /// The menu-bar label text: shows a running state, else an update count when any are pending.
    private var menuBarTitle: String {
        if model.busy { return "KegPilot — Running" }
        if model.updateCount > 0 { return "KegPilot — \(model.updateCount) update\(model.updateCount == 1 ? "" : "s")" }
        return "KegPilot"
    }
}

struct Dashboard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: BrewModel
    private var statusColor: Color { model.busy ? .orange : (model.failed ? .red : .green) }
    private var theme: Theme { Theme.resolve(model.appearanceMode, systemIsDark: colorScheme == .dark) }
    private var appearanceIcon: String {
        switch model.appearanceMode {
        case .paperyLight, .paperyDark: return "doc.plaintext"
        case .dark: return "moon.fill"
        case .light: return "sun.max.fill"
        case .system: return colorScheme == .dark ? "moon.fill" : "sun.max.fill"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(nsImage: BrandImages.icon(dark: colorScheme == .dark)).resizable().interpolation(.high)
                    .frame(width: 54, height: 54).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("KegPilot").font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(theme.text)
                    Text("Homebrew from your menu bar.")
                        .foregroundStyle(theme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(AppInfo.versionString)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(theme.tertiaryText)
                        .accessibilityLabel("App \(AppInfo.versionString)")
                    if model.installingUpdate {
                        HStack(spacing: 4) {
                            ProgressView().controlSize(.small).scaleEffect(0.6)
                            Text("\(model.updateInstallStage.isEmpty ? "Updating" : model.updateInstallStage) \(Int(model.updateInstallProgress * 100))%")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(theme.accent.opacity(0.15), in: Capsule())
                        .foregroundStyle(theme.accent)
                        .accessibilityLabel("Updating KegPilot, \(Int(model.updateInstallProgress * 100)) percent")
                    } else if model.appUpdateAvailable, let latest = model.latestAppVersion {
                        Button { model.installUpdate() } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.circle.fill").font(.system(size: 9))
                                Text("Update to \(latest)")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(theme.accent.opacity(0.15), in: Capsule())
                            .foregroundStyle(theme.accent)
                        }
                        .buttonStyle(.plain)
                        .help("Download and install KegPilot \(latest), then relaunch")
                        .accessibilityLabel("Update to KegPilot \(latest). Downloads, installs, and relaunches.")
                    }
                }
                Spacer()
                Menu {
                    if model.installingUpdate {
                        Text(model.updateInstallStage.isEmpty ? "Updating…" : "\(model.updateInstallStage) \(Int(model.updateInstallProgress * 100))%")
                    } else if model.appUpdateAvailable, let latest = model.latestAppVersion {
                        Button("Update to \(latest)") { model.installUpdate() }
                        Button("View Release Notes…") { model.openAppReleasePage() }
                    } else {
                        Button(model.checkingAppUpdate ? "Checking for Updates…" : "Check for Updates…") {
                            model.checkForAppUpdate(manual: true)
                        }.disabled(model.checkingAppUpdate)
                    }
                    if let status = model.appUpdateStatus {
                        Text(status)
                    }
                    Divider()
                    Button("Keyboard Shortcuts…") {
                        ShortcutsWindowController.shared.show(
                            appearance: model.appearanceMode,
                            systemIsDark: colorScheme == .dark
                        )
                    }
                    Button("Retry Homebrew Detection") { model.prepare() }.disabled(model.busy)
                    Link("Homebrew Documentation", destination: URL(string: "https://docs.brew.sh/Manpage")!)
                } label: {
                    Label("Options", systemImage: "ellipsis.circle")
                }
                .menuStyle(.button)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .help("KegPilot options")
                Button {
                    dismiss()
                } label: {
                    Label("Close", systemImage: "xmark.circle")
                }
                .buttonStyle(.bordered).controlSize(.small)
                .fixedSize()
                .keyboardShortcut("w")
                .help("Close this panel; KegPilot stays in the menu bar")
                .accessibilityLabel("Close panel")
                Button(role: .destructive) {
                    NSApp.terminate(nil)
                } label: {
                    Label("Quit", systemImage: "power")
                }
                .buttonStyle(.bordered).controlSize(.small)
                .fixedSize()
                .keyboardShortcut("q")
                .disabled(model.busy)
                .help(model.busy ? "Stop the running command before quitting" : "Quit KegPilot")
                .accessibilityLabel("Quit KegPilot")
            }
            HStack(spacing: 10) {
                Label("Appearance", systemImage: appearanceIcon)
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(theme.secondaryText)
                Spacer()
                Picker("Appearance", selection: $model.appearance) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }.pickerStyle(.menu).fixedSize().labelsHidden()
                    .accessibilityLabel("App appearance")
            }
            SegmentedTabBar(
                selection: $model.selectedTab,
                theme: theme,
                tabs: [
                    .init(tag: "Maintenance", title: "Maintenance"),
                    .init(tag: "Installed", title: "Installed"),
                    .init(tag: "Updates",
                          title: model.updatesLoaded ? "Updates (\(model.updates.count))" : "Updates"),
                ]
            )
            .background {
                // Invisible, always-mounted shortcut sinks. Because the per-tab buttons only exist
                // while their tab is showing, their `.keyboardShortcut` is dead from other tabs.
                // These zero-size buttons stay in the hierarchy on every tab, so their shortcuts are
                // always live: each one first switches `selectedTab` to the owning section (moving
                // the window to that tab), then invokes the action. The model methods don't depend
                // on the tab view being rendered, so running them in the same closure is safe.
                Group {
                    // Tab navigation.
                    Button("") { model.selectedTab = "Maintenance" }.kegShortcut("tab1")
                    Button("") { model.selectedTab = "Installed" }.kegShortcut("tab2")
                    Button("") { model.selectedTab = "Updates" }.kegShortcut("tab3")
                    // Maintenance actions — jump to Maintenance, then run the brew command.
                    ForEach(BrewAction.all.filter { KeyboardShortcuts.find($0.command) != nil }) { action in
                        Button("") { model.selectedTab = "Maintenance"; model.perform(action) }
                            .kegShortcut(action.command)
                            .disabled(model.busy || !model.ready)
                    }
                    // Brewfile — on the Maintenance tab.
                    Button("") { model.selectedTab = "Maintenance"; model.exportBrewfile() }
                        .kegShortcut("export").disabled(model.busy || !model.ready)
                    Button("") { model.selectedTab = "Maintenance"; model.chooseBrewfileToRestore() }
                        .kegShortcut("restore").disabled(model.busy || !model.ready)
                    // Updates — jump to the Updates tab, then check/refresh.
                    Button("") { model.selectedTab = "Updates"; model.checkUpdates() }
                        .kegShortcut("check").disabled(model.busy || !model.ready)
                    Button("") { model.selectedTab = "Updates"; model.refreshDefinitions() }
                        .kegShortcut("refreshdef").disabled(model.busy || !model.ready)
                    // Console input — focus the brew input bar.
                    Button("") { model.focusInputRequest = true }.kegShortcut("focusinput")
                }.frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
            }
            ZStack(alignment: .top) {
                if model.selectedTab == "Installed" {
                    InstalledView(model: model)
                        .transition(.opacity)
                } else if model.selectedTab == "Updates" {
                    UpdatesView(model: model)
                        .transition(.opacity)
                } else {
                    maintenanceSection
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.22), value: model.selectedTab)
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "terminal").foregroundStyle(theme.text)
                    Text(model.command).font(.system(size: 12, weight: .medium, design: .monospaced)).lineLimit(1).truncationMode(.middle).foregroundStyle(theme.text).help(model.command)
                    Spacer()
                    if model.busy { ProgressView().controlSize(.small).scaleEffect(0.7) }
                    Circle().fill(statusColor).frame(width: 6, height: 6)
                    Text(model.status).font(.system(size: 11, weight: .medium)).foregroundStyle(theme.text)
                }.padding(12)
                Divider()
                ConsoleOutput(output: model.output, follow: model.follow, theme: theme)
                    .frame(height: 140)
                Divider()
                if !model.downloads.isEmpty {
                    LiveDownloads(downloads: model.downloads, theme: theme)
                    Divider()
                }
                if model.awaitingInput {
                    HStack(spacing: 10) {
                        Image(systemName: "questionmark.circle.fill").foregroundStyle(theme.accent)
                        Text(model.promptText)
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button { model.answer(false) } label: { Text("No") }
                            .buttonStyle(.bordered).controlSize(.small)
                            .keyboardShortcut(.cancelAction)
                            .help("Send “n” — abort the command")
                        Button { model.answer(true) } label: { Text("Yes") }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                            .keyboardShortcut(.defaultAction)
                            .help("Send “y” — proceed")
                    }
                    .font(.system(size: 11)).padding(10)
                    .background(theme.accent.opacity(0.10))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(model.promptText). Press Yes to proceed or No to abort.")
                    Divider()
                }
                if model.awaitingPassword {
                    PasswordPromptBar(model: model, theme: theme)
                    Divider()
                }
                if let recovery = model.recovery, !model.busy {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.clockwise.circle.fill").foregroundStyle(theme.warning)
                        Text(recovery.message)
                            .font(.system(size: 11))
                            .foregroundStyle(theme.text).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button { model.dismissRecovery() } label: { Text("Dismiss") }
                            .buttonStyle(.bordered).controlSize(.small)
                            .help("Hide this suggestion")
                        Button { model.performRecovery() } label: { Label(recovery.actionTitle, systemImage: recovery.actionSymbol) }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                            .disabled(!model.ready)
                            .help(recovery.actionHelp)
                    }
                    .font(.system(size: 11)).padding(10)
                    .background(theme.warning.opacity(0.12))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(recovery.message) \(recovery.actionTitle), or Dismiss.")
                    Divider()
                }
                if let restore = model.brewfileRestoreCandidate, !model.busy {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.arrow.down.on.square").foregroundStyle(theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Restore from this Brewfile?").font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.text)
                            Text(restore.lastPathComponent).font(.system(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
                                .lineLimit(1).truncationMode(.middle).help(restore.path)
                        }
                        Spacer(minLength: 8)
                        Button { model.cancelRestoreBrewfile() } label: { Text("Cancel") }
                            .buttonStyle(.bordered).controlSize(.small)
                        Button { model.confirmRestoreBrewfile() } label: { Label("Install", systemImage: "square.and.arrow.down") }
                            .buttonStyle(.borderedProminent).controlSize(.small).disabled(!model.ready)
                            .help("Run brew bundle install with the chosen Brewfile")
                    }
                    .font(.system(size: 11)).padding(10)
                    .background(theme.accent.opacity(0.10))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Restore from Brewfile \(restore.lastPathComponent). Install or Cancel.")
                    Divider()
                }
                if let pending = model.consoleCommandCandidate, !model.busy {
                    let reason = model.consoleCommandReason ?? "may modify your system"
                    let commandText = "brew " + pending.joined(separator: " ")
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(theme.warning)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Run this command? It \(reason).").font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.text)
                            Text(commandText).font(.system(size: 10, design: .monospaced)).foregroundStyle(theme.secondaryText)
                                .lineLimit(1).truncationMode(.middle).help(commandText)
                        }
                        Spacer(minLength: 8)
                        Button { model.cancelConsoleCommand() } label: { Text("Cancel") }
                            .buttonStyle(.bordered).controlSize(.small)
                        Button(role: .destructive) { model.confirmConsoleCommand() } label: { Label("Run", systemImage: "play.fill") }
                            .buttonStyle(.borderedProminent).controlSize(.small).disabled(!model.ready)
                            .help("Run \(commandText)")
                    }
                    .font(.system(size: 11)).padding(10)
                    .background(theme.warning.opacity(0.12))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Confirm command \(commandText). It \(reason). Run or Cancel.")
                    Divider()
                }
                BrewInputBar(model: model, theme: theme, requestFocus: $model.focusInputRequest)
                Divider()
                HStack(spacing: 12) {
                    Button { model.copy() } label: { Label("Copy", systemImage: "doc.on.doc") }.disabled(model.output.isEmpty && model.downloads.isEmpty).kegShortcut("copy").help("Copy visible output · ⌘⇧C")
                    Button { model.clear() } label: { Label("Clear", systemImage: "trash") }.disabled(model.output.isEmpty).kegShortcut("clear").help("Clear console · ⌘⌫")
                    Toggle("Follow", isOn: $model.follow).toggleStyle(.checkbox).help("Scroll to new output automatically")
                    Spacer()
                    Button(role: .destructive) { model.stop() } label: { Label(model.stopping ? "Stopping" : "Stop", systemImage: "stop.fill") }
                        .disabled(!model.busy || !model.ready || model.stopping).kegShortcut("stop").help("Stop the running command · ⌘.")
                }.font(.system(size: 11)).controlSize(.small).padding(10).foregroundStyle(theme.text)
            }.background(theme.consoleBackground, in: RoundedRectangle(cornerRadius: 12))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.consoleBorder))
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.brewPath ?? "Looking for Homebrew…").font(.system(size: 10, design: .monospaced))
                    if let start = model.started {
                        HStack(spacing: 4) {
                            Text("Started \(start.formatted(date: .omitted, time: .shortened))")
                            if let code = model.exitCode { Text("· Exit \(code)") }
                            if let end = model.finished { Text("· \(Int(end.timeIntervalSince(start)))s") }
                            else { Text(start, style: .timer) }
                        }.font(.system(size: 10))
                    }
                }.foregroundStyle(theme.secondaryText)
                Spacer()
                if !model.ready && !model.busy { Button("Retry") { model.prepare() } }
                VStack(alignment: .trailing, spacing: 2) {
                    Text(model.busy ? "Safe to close this panel" : "One command at a time").font(.system(size: 10)).foregroundStyle(theme.secondaryText)
                    Text("MIT License · © 2026 Ahmad Farid Abbas").font(.system(size: 9)).foregroundStyle(theme.tertiaryText)
                }
            }
        }.padding(20).frame(width: 550)
        .background(themeBackground)
        .environment(\.theme, theme)
        .tint(theme.accent)
        .onChange(of: colorScheme) { scheme in model.applyAppearance() }
    }

    /// The Maintenance tab's content (action grid + Brewfile backup row), factored out so the
    /// tab switcher can transition it in/out as one unit.
    @ViewBuilder private var maintenanceSection: some View {
        VStack(spacing: 10) {
            ScrollView(.vertical, showsIndicators: true) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(BrewAction.all) { action in
                    Button { model.perform(action) } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: action.icon).font(.system(size: 19)).foregroundStyle(theme.accent).frame(width: 25, height: 25)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(action.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(theme.text)
                                Text(action.detail).font(.system(size: 11)).foregroundStyle(theme.secondaryText).fixedSize(horizontal: false, vertical: true)
                                Text(action.commandLabel).font(.system(size: 10, design: .monospaced)).foregroundStyle(theme.tertiaryText)
                            }
                            Spacer(minLength: 0)
                        }.frame(maxWidth: .infinity, minHeight: 67, maxHeight: 67, alignment: .topLeading).padding(11)
                        .background(theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.surfaceBorder))
                        .contentShape(RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).disabled(model.busy || !model.ready)
                    .opacity(model.busy || !model.ready ? 0.55 : 1)
                    .accessibilityLabel("\(action.title). \(action.detail). \(action.kind == .prompt ? "Type the argument in the console" : "Run") \(action.commandLabel)")
                    .help("\(action.commandLabel)" + (KeyboardShortcuts.find(action.command).map { " · \($0.display)" } ?? ""))
                }
            }
            }
            // Same height as the original three rows of two tiles (3 × 89 + 2 × 10), so adding more
            // actions scrolls inside this box instead of growing the panel.
            .frame(height: 287)
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.arrow.down.square").font(.system(size: 17)).foregroundStyle(theme.accent).frame(width: 25, height: 25)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Brewfile backup").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.text)
                    Text("Save your setup, or restore it from a Brewfile.").font(.system(size: 10)).foregroundStyle(theme.secondaryText)
                }
                Spacer(minLength: 6)
                Button("Export") { model.exportBrewfile() }
                    .controlSize(.small).help("Save a Brewfile with brew bundle dump · ⌘E")
                Button("Restore") { model.chooseBrewfileToRestore() }
                    .controlSize(.small).help("Install from a Brewfile with brew bundle install · ⌘⇧B")
            }.disabled(model.busy || !model.ready)
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(theme.surfaceBorder))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Brewfile backup. Export saves your setup; Restore installs from a Brewfile.")
        }
    }

    /// The root surface: native modes keep the translucent material; Papery uses a solid paper
    /// fill with a very faint procedural grain overlay for a stationery feel.
    @ViewBuilder private var themeBackground: some View {
        if theme.usesMaterial {
            Rectangle().fill(.regularMaterial)
        } else {
            theme.background.overlay(PaperGrain(opacity: theme.grainOpacity))
        }
    }
}

/// The secure admin-password prompt shown in the console when `sudo` asks (a cask pkg install, e.g.
/// zoom). Extracted into its own small view for two reasons: (1) it owns the transient `@State`
/// password string so the field value never lives on the shared model; (2) keeping this out of the
/// large `Dashboard.body` avoids SwiftUI's "unable to type-check in reasonable time" on the heavy
/// surrounding expression (same reason `ConsoleOutput` was extracted). Mirrors the `[y/n]` bar's
/// accent styling with a `SecureField` + Submit/Cancel.
struct PasswordPromptBar: View {
    @ObservedObject var model: BrewModel
    let theme: Theme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(theme.accent)
            VStack(alignment: .leading, spacing: 4) {
                Text("Homebrew needs your Mac password to install this app.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                SecureField("Password", text: $model.passwordDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .frame(maxWidth: 220)
                    .onSubmit(submit)
            }
            Spacer(minLength: 8)
            Button(action: cancel) { Text("Cancel") }
                .buttonStyle(.bordered).controlSize(.small)
                .keyboardShortcut(.cancelAction)
                .help("Decline — the install stops without changing anything")
            Button(action: submit) { Text("Submit") }
                .buttonStyle(.borderedProminent).controlSize(.small)
                .keyboardShortcut(.defaultAction)
                .disabled(model.passwordDraft.isEmpty)
                .help("Send your password to the installer (used once, never stored)")
        }
        .font(.system(size: 11)).padding(10)
        .background(theme.accent.opacity(0.10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Homebrew needs your Mac password to install this app. Enter it and press Submit, or Cancel to stop.")
    }

    /// Hand the typed password to the model (which forwards it to the askpass broker). The model
    /// zeroes/clears the draft as part of submit, so it isn't retained after use.
    private func submit() { model.submitPassword(model.passwordDraft) }
    private func cancel() { model.cancelPassword() }
}

/// A lightweight, static paper-grain overlay. Rendered once as a stack of faint tiled speckles
/// via a Canvas so it costs nothing per frame. Kept extremely subtle so text stays crisp.
struct PaperGrain: View {
    let opacity: Double
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func rand() -> Double {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                return Double(seed % 10_000) / 10_000
            }
            let count = Int((size.width * size.height) / 900)
            for _ in 0..<count {
                let x = rand() * size.width
                let y = rand() * size.height
                let s = 0.5 + rand() * 0.8
                let dark = rand() > 0.5
                let shade = dark ? Color.black : Color.white
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: s, height: s)),
                             with: .color(shade.opacity(0.35)))
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The console's scrolling text, backed by an `NSTextView` inside an `NSScrollView`.
///
/// A pure-SwiftUI `Text` (especially a large, selectable one) rendered inside a `ScrollView`
/// intermittently blanks out mid-scroll and re-lays-out the whole string on every `output`
/// mutation — which, during a `brew upgrade` with a live download counter updating ~10×/second,
/// starves the main thread and makes the menu-bar UI feel stuck. AppKit's `NSTextView` handles
/// large, incrementally-appended, selectable monospaced logs without blanking and only re-lays-out
/// the delta, so it fixes both the blank-on-scroll and the download-time lag.
struct ConsoleOutput: NSViewRepresentable {
    let output: String
    let follow: Bool
    let theme: Theme

    private static let placeholder = "Choose an action above.\nLive command output will appear here."
    private var isEmpty: Bool { output.isEmpty }
    private var displayText: String { isEmpty ? Self.placeholder : output }
    private var font: NSFont {
        NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0

        scrollView.documentView = textView
        context.coordinator.textView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        let color = isEmpty ? NSColor(theme.secondaryText) : NSColor(theme.text)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 2
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ]

        // Only rewrite storage when the text actually changed. This keeps typing/selection smooth
        // and avoids re-laying-out the whole log on unrelated view updates (theme, follow toggle).
        if context.coordinator.lastText != displayText {
            context.coordinator.lastText = displayText
            textView.textStorage?.setAttributedString(
                NSAttributedString(string: displayText, attributes: attributes)
            )
        } else {
            // Text unchanged but colors/theme may have: refresh attributes cheaply.
            textView.textStorage?.addAttributes(
                attributes,
                range: NSRange(location: 0, length: textView.textStorage?.length ?? 0)
            )
        }

        // Auto-scroll to the end only while Follow is on, and only when there's real output.
        if follow && !isEmpty {
            textView.scrollToEndOfDocument(nil)
        }
    }

    final class Coordinator {
        weak var textView: NSTextView?
        var lastText: String?
    }
}

/// The console's pinned live-download block (Option A: rendered outside the scrolling console so it
/// stays visible regardless of the Follow toggle). Homebrew's parallel download queue reports several
/// packages at once; this shows one row per package — spinner/✓, name, an inline mini progress bar,
/// percent, and brew's byte counter — rebuilt from the model's keyed `downloads`. Completed rows show
/// a green check at 100% and stay until every download finishes (then the model commits the block to
/// the log and it disappears). No name/bytes mismatch is possible because each row is its own entry.
struct LiveDownloads: View {
    let downloads: [DownloadEntry]
    let theme: Theme

    private var doneCount: Int { downloads.filter { $0.done }.count }
    private var title: String {
        let n = downloads.count
        return n == 1 ? "Downloading 1 item" : "Downloading \(n) items"
    }

    private static let rowHeight: CGFloat = 16
    private static let rowSpacing: CGFloat = 7
    private static let maxListHeight: CGFloat = 120   // ~5 rows, with a hint of the 6th
    private var listHeight: CGFloat {
        let n = CGFloat(downloads.count)
        guard n > 0 else { return 0 }
        return min(n * Self.rowHeight + (n - 1) * Self.rowSpacing, Self.maxListHeight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(theme.accent)
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.text)
                Spacer(minLength: 8)
                Text("\(doneCount)/\(downloads.count) done")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(theme.secondaryText)
                    .monospacedDigit()
            }
            // Cap the list height so a large batch (e.g. 21 upgrades) scrolls instead of
            // growing the panel past the bottom of the screen.
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                ForEach(downloads) { entry in
                    HStack(spacing: 8) {
                        Image(systemName: entry.done ? "checkmark.circle.fill" : "arrow.down.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(entry.done ? Color.green : theme.accent)
                            .frame(width: 14)
                        Text(entry.name)
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.text)
                            .lineLimit(1).truncationMode(.middle)
                            .frame(width: 150, alignment: .leading)
                            .help(entry.name)
                        // Explicit capsule bar instead of a system `ProgressView`. A SwiftUI
                        // `ProgressView` that is *born full* (an already-complete download when the
                        // panel first renders — e.g. after reopening the app) ignores the `.tint`
                        // applied that same frame and falls back to the system accent (blue). Drawing
                        // the fill color directly guarantees a done bar is always green, whether it
                        // finished live or was already complete at first paint.
                        GeometryReader { geo in
                            let barColor = entry.done ? Color.green : theme.accent
                            ZStack(alignment: .leading) {
                                Capsule().fill(barColor.opacity(0.18))
                                Capsule().fill(barColor)
                                    .frame(width: max(0, geo.size.width * entry.fraction))
                            }
                        }
                        .frame(height: 5)
                        .frame(maxWidth: .infinity)
                        Text(entry.byteSummary)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(theme.secondaryText)
                            .monospacedDigit()
                            .lineLimit(1)
                            .frame(width: 130, alignment: .trailing)
                    }
                    .frame(height: Self.rowHeight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(entry.name). \(entry.done ? "Downloaded" : "Downloading"). \(entry.byteSummary).")
                }
                }
            }
            // A ScrollView has no intrinsic height: with only `maxHeight` it collapses to zero when
            // the panel is tight, hiding every row. Give it an explicit height derived from the row
            // count (capped), so small batches fit exactly and large ones scroll.
            .frame(height: listHeight)
        }
        .padding(10)
        .background(theme.accent.opacity(0.08))
        .accessibilityElement(children: .contain)
    }
}


/// A custom segmented tab bar styled after the reference "card" look: a recessed rounded
/// track that holds the segments, with the selected segment drawn as a raised, lighter pill
/// (subtle border + soft shadow) and the unselected ones as plain tappable labels.
///
/// Replaces the native `.segmented` `Picker` for the Maintenance/Installed/Updates sections so
/// the tabs match the reference design across all five appearance themes (it derives its colors
/// from the resolved `Theme` rather than hardcoding the dark palette from the screenshot).
///
/// Compatible with macOS 13+ (no `@State`; selection is bound to the model's `@Published` value).
struct SegmentedTabBar: View {
    struct Item: Identifiable {
        let tag: String
        let title: String
        var id: String { tag }
    }

    @Binding var selection: String
    let theme: Theme
    let tabs: [Item]
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let isSelected = selection == tab.tag
                Button {
                    selection = tab.tag
                } label: {
                    Text(tab.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? theme.text : theme.secondaryText)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(theme.surface)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(theme.surfaceBorder)
                                    )
                                    .shadow(color: .black.opacity(0.14), radius: 1.5, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "selectedPill", in: pill)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                .help("Show \(tab.title)")
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(theme.field)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(theme.fieldBorder)
                )
        )
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: selection)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Section")
    }
}


/// Suppresses the AppKit keyboard focus ring on a SwiftUI segmented `Picker`.
///
/// SwiftUI's `.segmented` picker style is backed by an `NSSegmentedControl`. When it (or its window)
/// takes first responder, AppKit draws a blue focus ring around the selected segment. SwiftUI's
/// `.focusable(false)` doesn't reliably stop this, so we reach the backing control through the view
/// hierarchy and set `focusRingType = .none`. Rendered as a zero-size background so it never affects
/// layout.
private struct SegmentedFocusRingSuppressor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let probe = NSView(frame: .zero)
        DispatchQueue.main.async { Self.disableFocusRing(near: probe) }
        return probe
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async { Self.disableFocusRing(near: nsView) }
    }

    /// Walk up to the nearest common ancestor and back down to find sibling segmented controls.
    private static func disableFocusRing(near probe: NSView) {
        guard let container = probe.superview else { return }
        applyRecursively(from: container)
    }

    private static func applyRecursively(from view: NSView) {
        if let segmented = view as? NSSegmentedControl {
            segmented.focusRingType = .none
        }
        for subview in view.subviews { applyRecursively(from: subview) }
    }
}

extension View {
    /// Removes the blue keyboard focus ring drawn around a `.segmented` picker's selected segment.
    func hideSegmentedFocusRing() -> some View {
        background(SegmentedFocusRingSuppressor().frame(width: 0, height: 0))
    }
}

/// A thin NSTextField subclass that intercepts Up/Down arrow keys for history navigation and
/// passes everything else to the standard field editor. Used by BrewConsoleTextField below.
final class HistoryTextField: NSTextField {
    var onUp: (() -> Void)?
    var onDown: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 126: onUp?()    // Up arrow
        case 125: onDown?()  // Down arrow
        default:  super.keyDown(with: event)
        }
    }
}

/// An NSTextField wrapped for SwiftUI that handles Up/Down history, Return submit, focus requests,
/// and the onChange callback — all compatible with macOS 13+.
struct BrewConsoleTextField: NSViewRepresentable {
    @Binding var text: String
    @Binding var requestFocus: Bool
    let placeholder: String
    let isEnabled: Bool
    var onSubmit: () -> Void
    var onUp: () -> Void
    var onDown: () -> Void
    var onChange: (String) -> Void
    var font: NSFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    var textColor: NSColor = .labelColor

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> HistoryTextField {
        let field = HistoryTextField()
        field.placeholderString = placeholder
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = font
        field.textColor = textColor
        field.isEnabled = isEnabled
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.submitted(_:))
        field.onUp = onUp
        field.onDown = onDown
        context.coordinator.field = field
        return field
    }

    func updateNSView(_ field: HistoryTextField, context: Context) {
        if field.stringValue != text { field.stringValue = text }
        field.isEnabled = isEnabled
        field.textColor = textColor
        field.font = font
        field.onUp = onUp
        field.onDown = onDown
        // Handle focus request from ⌘L.
        if requestFocus {
            DispatchQueue.main.async {
                field.window?.makeFirstResponder(field)
                // Park the caret after any pre-filled text (e.g. "search ") instead of selecting it.
                field.currentEditor()?.selectedRange = NSRange(location: (field.stringValue as NSString).length, length: 0)
                self.requestFocus = false
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: BrewConsoleTextField
        weak var field: HistoryTextField?
        init(_ parent: BrewConsoleTextField) { self.parent = parent }

        @objc func submitted(_ sender: Any) {
            parent.onSubmit()
        }

        func controlTextDidChange(_ obj: Notification) {
            if let field = obj.object as? NSTextField {
                let newValue = field.stringValue
                if parent.text != newValue {
                    parent.text = newValue
                    parent.onChange(newValue)
                }
            }
        }
    }
}

/// The brew command input bar shown at the bottom of the console, above the Copy/Clear toolbar.
///
/// Lets the user type any brew command (with or without the `brew` prefix) and submit it with
/// Return. Up/Down arrow keys navigate history. ⌘L focuses the field from anywhere in the panel.
/// Input is validated against a strict allowlist (alphanumerics + common brew flag chars) before
/// any subprocess is spawned, so shell metacharacters can never reach the process environment.
/// Compatible with macOS 13+ (no .onKeyPress, no @State macro).
struct BrewInputBar: View {
    @ObservedObject var model: BrewModel
    let theme: Theme
    @Binding var requestFocus: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text("brew")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.accent)
                .padding(.leading, 10)

            BrewConsoleTextField(
                text: $model.consoleInput,
                requestFocus: $requestFocus,
                placeholder: "install, upgrade, info, search \u{2026}",
                isEnabled: model.ready && !model.busy,
                onSubmit: { model.runConsoleInput() },
                onUp:     { model.historyUp() },
                onDown:   { model.historyDown() },
                onChange: { _ in model.didTypeInConsoleInput() },
                font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
                textColor: NSColor(theme.text)
            )
            .frame(maxWidth: .infinity)
            .help("Type a brew command and press Return. \u{2191}\u{2193} navigates history. \u{2318}L focuses this field.")

            if !model.consoleInput.isEmpty {
                Button {
                    model.consoleInput = ""
                    model.historyIndex = -1
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("Clear input")
            }

            Button { model.runConsoleInput() } label: {
                Image(systemName: "return")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(model.consoleInput.isEmpty || model.busy || !model.ready
                                     ? theme.tertiaryText : theme.accent)
            }
            .buttonStyle(.plain)
            .disabled(model.consoleInput.isEmpty || model.busy || !model.ready)
            .padding(.trailing, 10)
            .help("Run brew command \u{B7} Return")
        }
        .frame(height: 32)
        .background(theme.surface.opacity(0.6))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Brew command input. Type a brew command and press Return.")
    }
}
