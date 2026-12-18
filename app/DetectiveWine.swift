import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main
struct DetectiveWine: App {
    var body: some Scene {
        Window("DetectiveWine", id: "main") {
            PatchWindow()
                .frame(minWidth: 700, minHeight: 450)
        }
        .defaultSize(width: 810, height: 670)
    }
}

final class PatchViewState: ObservableObject {
    @Published var bottles: [Bottle] = []
    @Published var additionalBottles = (UserDefaults.standard.stringArray(forKey: "additionalBottles") ?? []).map { URL(fileURLWithPath: $0) }
    @Published var selectedBottle: Bottle.ID?
    @Published var packages: [PatchPackage] = []
    @Published var selectedPatches: Set<String> = []
    @Published var options = PatchOptions()
    @Published var hasPatch = false
    @Published var patchIsCurrent = false
    @Published var showMaskConfirmation = false
    @Published var showRemoveConfirmation = false
    @Published var operation: String?
    @Published var errorMessage = ""
    @Published var showError = false
}

struct PatchWindow: View {
    @AppStorage("enabledPatchIDs") private var savedSelection = ""
    @StateObject private var model = PatchViewState()

    var bottle: Bottle? { model.bottles.first { $0.id == model.selectedBottle } }
    var settingsOnly: Bool { bottle?.settingsOnly == true }
    var enabled: [PatchPackage] {
        model.packages.filter { $0.id == PatchStore.builtInPatchID || model.selectedPatches.contains($0.id) }
    }
    var optionalPackages: [PatchPackage] { model.packages.filter { $0.id != PatchStore.builtInPatchID } }
    var body: some View {
        let build = bottle.flatMap { PatchStore.crossoverBuild($0.crossover) }
        let compatible = bottle.map { $0.supports($0.crossover) } ?? false
        HSplitView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("CrossOver Bottles").font(.headline)
                    Spacer()
                    Button { refresh() } label: { Image(systemName: "arrow.clockwise") }
                        .help("Refresh bottles and patches")
                }
                if model.bottles.isEmpty {
                    ContentUnavailableView("No bottles found", systemImage: "shippingbox", description: Text("Choose a CrossOver bottle folder."))
                } else {
                    List(model.bottles, selection: $model.selectedBottle) { item in
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.isARM64 ? "\(item.name) · ARM64" : item.name).fontWeight(.medium)
                                Text(item.hasGame ? "Silver Palace installed" : "Silver Palace not installed")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        } icon: { Image(systemName: item.hasGame ? "shippingbox.fill" : "shippingbox") }
                        .tag(item.id)
                        .help(item.folder.path)
                        .padding(.vertical, 5)
                    }
                    .listStyle(.sidebar)
                }
                Button("Choose Bottle Folder…", systemImage: "folder") { chooseBottle() }
            }
            .padding(16)
            .frame(minWidth: 235, idealWidth: 245, maxWidth: 320)

            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DetectiveWine").font(.largeTitle.bold())
                    Text("Patch for Silver Palace").font(.title3).foregroundStyle(.secondary)
                }
                TabView {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            GroupBox {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack {
                                        Label(bottle?.crossover.lastPathComponent ?? "Select a bottle",
                                              systemImage: (settingsOnly ? compatible : build == PatchStore.testedBuild) ? "checkmark.circle.fill" : "exclamationmark.circle")
                                            .lineLimit(1).truncationMode(.middle)
                                            .help(bottle?.crossover.path ?? "")
                                        Spacer()
                                        Button("Choose CrossOver…") { chooseCrossOver() }
                                            .disabled(bottle == nil)
                                    }
                                    if let bottle {
                                        Text(bottle.crossover.path).lineLimit(1).truncationMode(.middle)
                                            .font(.caption).foregroundStyle(.secondary)
                                        if settingsOnly {
                                            Text(compatible ? "Preview \(build ?? "") · No Rosetta patch" : "Choose CrossOver Preview with ARM64 support.")
                                        } else {
                                            Text(build == PatchStore.testedBuild ? "Build \(PatchStore.testedBuild)" :
                                                    PatchStore.accepts(build) ? "Build \(build ?? "") · Untested" :
                                                    "\(build ?? "CrossOver unavailable") · Requires 26.3.0")
                                        }
                                    }
                                    Label(settingsOnly ? (model.patchIsCurrent ? "Settings applied" : "Choose settings in Additional") :
                                          (model.patchIsCurrent ? "Patch installed" : model.hasPatch ? "Patch update available" : "Patch available"),
                                          systemImage: model.patchIsCurrent ? "checkmark.circle.fill" : "wrench")
                                }
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let bottle, !bottle.hasGame {
                                Text("Install Silver Palace in this bottle through CrossOver first.").foregroundStyle(.secondary)
                            }
                            if !settingsOnly && !optionalPackages.isEmpty {
                                DisclosureGroup("Installed Patch Packages") {
                                    ScrollView {
                                        VStack(alignment: .leading, spacing: 8) {
                                            ForEach(optionalPackages) { package in
                                                Toggle(package.manifest.name, isOn: Binding(
                                                    get: { model.selectedPatches.contains(package.id) },
                                                    set: { value in
                                                        if value { model.selectedPatches.insert(package.id) } else { model.selectedPatches.remove(package.id) }
                                                        savedSelection = model.selectedPatches.sorted().joined(separator: ",")
                                                        checkPatch()
                                                    }
                                                ))
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    .frame(maxHeight: 105)
                                }
                            }
                            Text("Close all apps in this bottle before applying changes. Use Additional for optional settings.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        .padding(14)
                    }
                    .tabItem { Text("Patch") }

                    additionalOptions
                        .tabItem { Text("Additional") }
                }
                HStack {
                    if let operation = model.operation {
                        ProgressView().controlSize(.small)
                        Text(operation).font(.callout)
                    }
                    Spacer()
                    Button(settingsOnly ? "Remove Settings…" : "Remove Patch…", role: .destructive) { model.showRemoveConfirmation = true }
                        .disabled(!model.hasPatch)
                    Button("Open CrossOver") { openCrossOver() }
                        .disabled(!model.patchIsCurrent)
                    Button(settingsOnly ? "Apply Settings" : model.hasPatch ? "Update Patch" : "Install Patch") { install() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.patchIsCurrent || bottle?.hasGame != true ||
                                  !compatible ||
                                  (settingsOnly ? (!model.hasPatch && model.options == PatchOptions()) :
                                    !enabled.contains { $0.id == PatchStore.builtInPatchID }))
                }
            }
            .padding(22)
            .frame(minWidth: 420)
        }
        .disabled(model.operation != nil)
        .onAppear { refresh(initial: true) }
        .onChange(of: model.selectedBottle) { loadOptions() }
        .onChange(of: model.options) { checkPatch() }
        .alert("Enable Mask CPU & GPU?", isPresented: $model.showMaskConfirmation) {
            Button("Confirm") { model.options.preset = .minimum }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This changes only the CPU and GPU names displayed in the launcher and may prevent the “System Configuration Notice” warning. Trusted Device on the website still shows VirtualApple.")
        }
        .confirmationDialog(settingsOnly ? "Remove DetectiveWine settings from this bottle?" : "Remove the patch from this bottle?", isPresented: $model.showRemoveConfirmation) {
            Button(settingsOnly ? "Remove Settings" : "Remove Patch", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(settingsOnly ? "Close the bottle’s apps first. This removes DetectiveWine settings and any previous DetectiveWine runtime override." : "Close the bottle’s apps first. This restores the bottle’s previous Wine configuration.")
        }
        .alert("DetectiveWine", isPresented: $model.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage)
        }
    }

    private var additionalOptions: some View {
        ScrollView {
            if bottle?.hasGame == true {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Silver Palace").font(.headline)
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Disable Internal Browser (may save ~1 GB RAM)", isOn: $model.options.disableBrowser)
                            .help("The three browser processes used about 1 GB including compressed memory. Actual RAM savings vary.")
                        if model.options.disableBrowser {
                            Label("Gacha history will be unavailable. Other in-game web pages may stop working.",
                                  systemImage: "exclamationmark.triangle.fill")
                                .font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Auto Close Launcher (may save ~650 MB)", isOn: $model.options.autoCloseLauncher)
                            .help("Asks the Silver Palace launcher to quit after 30 seconds. The estimate includes compressed memory.")
                        if model.options.autoCloseLauncher {
                            Text(settingsOnly ? "Use the original Silver Palace shortcut in CrossOver. The helper requests a normal launcher exit after 30 seconds." : "Requests a normal exit 30 seconds after the game starts. Reopen the launcher to play again.")
                                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Divider()
                    Text("All apps in this bottle").font(.headline)
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle("Optimize GPU Memory (4 GiB)", isOn: $model.options.optimizeGPU)
                        Text("Reports a 4 GiB local budget to D3DMetal apps. Silver Palace used about 900 MB less graphics memory in testing. Texture quality may vary.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Toggle("Show Metal HUD (FPS and GPU time)", isOn: $model.options.metalHUD)
                    if !settingsOnly {
                        Toggle("Mask CPU & GPU", isOn: Binding(
                            get: { model.options.preset != nil },
                            set: { enabled in
                                if enabled { model.showMaskConfirmation = true }
                                else { model.options.preset = nil }
                            }
                        ))
                        if let preset = model.options.preset {
                            VStack(alignment: .leading, spacing: 4) {
                                Picker("Preset", selection: $model.options.preset) {
                                    ForEach(HardwarePreset.allCases, id: \.self) { item in
                                        Text(item.rawValue).tag(Optional(item))
                                    }
                                }
                                Text("\(preset.names.cpu) · \(preset.names.gpu)")
                            }
                            .font(.callout)
                        }
                    }
                    Text("Restart the bottle after applying changes.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            } else {
                Text("Select a bottle with Silver Palace installed.").padding()
            }
        }
    }

    func fail(_ error: Error) {
        model.errorMessage = error.localizedDescription
        model.showError = true
    }

    func refresh(initial: Bool = false) {
        model.bottles = PatchStore.bottles(extra: model.additionalBottles)
        if !model.bottles.contains(where: { $0.id == model.selectedBottle }) {
            model.selectedBottle = model.bottles.first(where: \.hasGame)?.id ?? model.bottles.first?.id
        }
        model.packages = PatchStore.packages()
        if initial { model.selectedPatches = Set(savedSelection.split(separator: ",").map(String.init)) }
        loadOptions()
    }

    func loadOptions() {
        let options = bottle.flatMap { PatchStore.options(in: $0) } ?? PatchOptions()
        model.options = settingsOnly ? options.standalone : options
        checkPatch()
    }

    func checkPatch() {
        guard let bottle else {
            model.hasPatch = false
            model.patchIsCurrent = false
            return
        }
        let configuration = PatchStore.managedConfiguration(in: bottle)
        let hasLegacyShortcut = PatchStore.managedScript(in: bottle) != nil
        let installedOptions = PatchStore.options(in: bottle)
        model.hasPatch = configuration != nil || hasLegacyShortcut || installedOptions != PatchOptions()
        if settingsOnly {
            let shortcutReady = !model.options.autoCloseLauncher ||
                (try? String(contentsOf: bottle.folder.appendingPathComponent(PatchStore.shortcutPath), encoding: .utf8))?.contains(PatchStore.closeMarker) == true
            model.patchIsCurrent = model.hasPatch && shortcutReady && configuration == nil && !hasLegacyShortcut &&
                installedOptions == model.options && bottle.supports(bottle.crossover)
            return
        }
        let selected = enabled
        let source = bottle.crossover
        guard !hasLegacyShortcut, installedOptions == model.options,
              let build = PatchStore.crossoverBuild(source),
              let runtime = try? PatchStore.runtime(for: selected, source: source, build: build) else {
            model.patchIsCurrent = false
            return
        }
        model.patchIsCurrent = configuration == PatchStore.runtimeConfiguration(runtime) &&
            PatchStore.patched(runtime, packages: selected)
    }

    func pickFolder(_ prompt: String, location: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.message = prompt
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = location
        return panel.runModal() == .OK ? panel.url?.resolvingSymlinksInPath() : nil
    }

    func chooseCrossOver() {
        guard let bottle else { return }
        let panel = NSOpenPanel()
        panel.message = "Choose the CrossOver app to use for this bottle."
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = bottle.crossover.deletingLastPathComponent()
        guard panel.runModal() == .OK, let app = panel.url?.resolvingSymlinksInPath() else { return }
        guard bottle.supports(app) else {
            fail(PatchError(bottle.isARM64 ? "Choose CrossOver Preview with ARM64 support." : "Choose CrossOver 26.3.0 or CrossOver Preview."))
            return
        }
        bottle.crossover = app
        if settingsOnly { model.options = model.options.standalone }
        checkPatch()
    }

    func chooseBottle() {
        guard let folder = pickFolder("Choose a CrossOver bottle folder.", location: PatchStore.support.appendingPathComponent("CrossOver/Bottles")) else { return }
        guard PatchStore.fm.fileExists(atPath: folder.appendingPathComponent("cxbottle.conf").path) else {
            fail(PatchError("This folder does not contain a CrossOver bottle configuration."))
            return
        }
        if !model.additionalBottles.contains(folder) {
            model.additionalBottles.append(folder)
            UserDefaults.standard.set(model.additionalBottles.map(\.path), forKey: "additionalBottles")
        }
        refresh()
        model.selectedBottle = folder
    }

    func install() {
        guard let bottle, let build = PatchStore.crossoverBuild(bottle.crossover), bottle.supports(bottle.crossover) else { return }
        if !settingsOnly && build != PatchStore.testedBuild {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Install on untested CrossOver build \(build)?"
            alert.informativeText = "The patch was tested on \(PatchStore.testedBuild). Apps in this bottle may fail to start. Use Remove Patch to restore the previous configuration."
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Install Anyway")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        let selectedPackages = settingsOnly ? [] : enabled
        let options = model.options
        perform(settingsOnly ? "Applying settings…" : "Installing patch…") {
            try PatchStore.install(selectedPackages, in: bottle, options: options, build: build)
        }
    }

    func remove() {
        guard let bottle else { return }
        perform(settingsOnly ? "Removing settings…" : "Removing patch…") { try PatchStore.remove(from: bottle) }
    }

    func openCrossOver() {
        guard let crossover = bottle?.crossover else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        if let identifier = Bundle(url: crossover)?.bundleIdentifier {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            configuration.createsNewApplicationInstance = !running.isEmpty && !running.contains { $0.bundleURL?.path == crossover.path }
        }
        NSWorkspace.shared.openApplication(at: crossover, configuration: configuration) { _, error in
            if let error { Task { @MainActor in fail(error) } }
        }
    }

    func perform(_ label: String, work: @escaping @Sendable () throws -> Void) {
        let folders = model.additionalBottles + model.bottles.map(\.folder)
        let cleanCache = !settingsOnly || bottle.flatMap { PatchStore.managedConfiguration(in: $0) } != nil
        model.operation = label
        Task {
            do {
                let warning = try await Task.detached { () throws -> String? in
                    try work()
                    guard cleanCache else { return nil }
                    do {
                        try PatchStore.cleanUnusedRuntimes(extra: folders)
                        return nil
                    } catch {
                        return "Bottle updated. Runtime cleanup could not finish. \(error.localizedDescription)"
                    }
                }.value
                loadOptions()
                if let warning { fail(PatchError(warning)) }
            } catch {
                checkPatch()
                fail(error)
            }
            model.operation = nil
        }
    }
}
