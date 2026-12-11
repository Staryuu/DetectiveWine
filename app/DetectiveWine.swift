import SwiftUI
import AppKit

@main
struct DetectiveWine: App {
    var body: some Scene {
        Window("DetectiveWine", id: "main") {
            PatchWindow()
                .frame(minWidth: 700, minHeight: 450)
        }
        .defaultSize(width: 810, height: 510)
    }
}

final class PatchViewState: ObservableObject {
    @Published var bottles: [Bottle] = []
    @Published var additionalBottles: [URL] = []
    @Published var selectedBottle: Bottle.ID?
    @Published var packages: [PatchPackage] = []
    @Published var selectedPatches: Set<String> = []
    @Published var hasPatch = false
    @Published var patchIsCurrent = false
    @Published var showRemoveConfirmation = false
    @Published var operation: String?
    @Published var errorMessage = ""
    @Published var showError = false
}

struct PatchWindow: View {
    @AppStorage("enabledPatchIDs") private var savedSelection = ""
    @StateObject private var model = PatchViewState()

    var bottle: Bottle? { model.bottles.first { $0.id == model.selectedBottle } }
    var enabled: [PatchPackage] {
        model.packages.filter { $0.id == PatchStore.builtInPatchID || model.selectedPatches.contains($0.id) }
    }
    var optionalPackages: [PatchPackage] { model.packages.filter { $0.id != PatchStore.builtInPatchID } }
    var body: some View {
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
                                Text(item.name).fontWeight(.medium)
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
                    HStack(spacing: 12) {
                        Text("Patch for Silver Palace").font(.title3).foregroundStyle(.secondary)
                        Link("Endfield FineWine reference", destination: URL(string: "https://github.com/stoicswe/Endfield_FineWine")!)
                            .font(.caption)
                    }
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 7) {
                        Label(PatchStore.crossoverBuild.map { "CrossOver \($0)" } ?? "CrossOver not found",
                              systemImage: PatchStore.crossoverBuild == PatchStore.supportedBuild ? "checkmark.circle.fill" : "exclamationmark.circle")
                        Label(model.patchIsCurrent ? "Patch installed" : model.hasPatch ? "Patch update available" : "Patch available",
                              systemImage: model.patchIsCurrent ? "checkmark.circle.fill" : "wrench")
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let bottle {
                    Text(bottle.name).font(.title2.bold())
                    Text(bottle.folder.path).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).help(bottle.folder.path)
                    if model.hasPatch {
                        Text("In CrossOver, open \(PatchStore.shortcutName) from this bottle.")
                    } else if !bottle.hasGame {
                        Text("Install Silver Palace in this bottle through CrossOver first.").foregroundStyle(.secondary)
                    }
                }
                DisclosureGroup("Additional Patch Packages") {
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
                            Button("Import Package…", systemImage: "plus") { importPackage() }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 105)
                }
                Spacer(minLength: 0)
                HStack {
                    if let operation = model.operation {
                        ProgressView().controlSize(.small)
                        Text(operation).font(.callout)
                    }
                    Spacer()
                    Button("Remove Patch…", role: .destructive) { model.showRemoveConfirmation = true }
                        .disabled(!model.hasPatch)
                    Button("Open CrossOver") { openCrossOver() }
                        .disabled(!model.hasPatch)
                    Button(model.hasPatch ? "Update Patch" : "Install Patch") { install() }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.patchIsCurrent || bottle?.hasGame != true ||
                                  !enabled.contains { $0.id == PatchStore.builtInPatchID } ||
                                  PatchStore.crossoverBuild != PatchStore.supportedBuild)
                }
            }
            .padding(22)
            .frame(minWidth: 420)
        }
        .disabled(model.operation != nil)
        .onAppear { refresh(initial: true) }
        .onChange(of: model.selectedBottle) { checkPatch() }
        .confirmationDialog("Remove the patch from this bottle?", isPresented: $model.showRemoveConfirmation) {
            Button("Remove Patch", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Close Silver Palace first. This removes the DetectiveWine shortcut from CrossOver. Your game data stays in the bottle.")
        }
        .alert("DetectiveWine", isPresented: $model.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage)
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
        checkPatch()
    }

    func checkPatch() {
        guard let bottle, let script = PatchStore.managedScript(in: bottle) else {
            model.hasPatch = false
            model.patchIsCurrent = false
            return
        }
        model.hasPatch = true
        let selected = enabled
        model.patchIsCurrent = (try? PatchStore.runtime(for: selected)).map {
            script == PatchStore.launcherScript(for: bottle, runtime: $0) &&
                PatchStore.registered(in: bottle) && PatchStore.patched($0, packages: selected)
        } ?? false
    }

    func pickFolder(_ prompt: String, location: URL? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.message = prompt
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = location
        return panel.runModal() == .OK ? panel.url?.resolvingSymlinksInPath() : nil
    }

    func chooseBottle() {
        guard let folder = pickFolder("Choose a CrossOver bottle folder.", location: PatchStore.support.appendingPathComponent("CrossOver/Bottles")) else { return }
        guard PatchStore.fm.fileExists(atPath: folder.appendingPathComponent("cxbottle.conf").path) else {
            fail(PatchError("This folder does not contain a CrossOver bottle configuration."))
            return
        }
        model.additionalBottles.append(folder)
        refresh()
        model.selectedBottle = folder
    }

    func importPackage() {
        guard let folder = pickFolder("Choose a patch package folder containing manifest.json.") else { return }
        do {
            let package = try PatchStore.importPackage(folder)
            model.selectedPatches.insert(package.id)
            savedSelection = model.selectedPatches.sorted().joined(separator: ",")
            refresh()
        } catch { fail(error) }
    }

    func install() {
        guard let bottle else { return }
        let selectedPackages = enabled
        perform("Installing patch…") { try PatchStore.install(selectedPackages, in: bottle) }
    }

    func remove() {
        guard let bottle else { return }
        perform("Removing patch…") { try PatchStore.remove(from: bottle) }
    }

    func openCrossOver() {
        guard let crossover = PatchStore.crossover else { return }
        NSWorkspace.shared.openApplication(at: crossover, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { Task { @MainActor in fail(error) } }
        }
    }

    func perform(_ label: String, work: @escaping @Sendable () throws -> Void) {
        model.operation = label
        Task {
            do { try await Task.detached { try work() }.value }
            catch { fail(error) }
            model.operation = nil
            checkPatch()
        }
    }
}
