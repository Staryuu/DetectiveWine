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
    @Published var ready = false
    @Published var operation: String?
    @Published var errorMessage = ""
    @Published var showError = false
}

struct PatchWindow: View {
    @AppStorage("enabledPatchIDs") private var savedSelection = "rosetta-register-nop"
    @StateObject private var model = PatchViewState()

    var bottle: Bottle? { model.bottles.first { $0.id == model.selectedBottle } }
    var enabled: [PatchPackage] { model.packages.filter { model.selectedPatches.contains($0.id) } }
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
                        Link("Based on Endfield FineWine research", destination: URL(string: "https://github.com/stoicswe/Endfield_FineWine")!)
                            .font(.caption)
                    }
                }
                GroupBox {
                    VStack(alignment: .leading, spacing: 7) {
                        Label(PatchStore.crossoverBuild.map { "CrossOver \($0)" } ?? "CrossOver not found",
                              systemImage: PatchStore.crossoverBuild == PatchStore.supportedBuild ? "checkmark.circle.fill" : "exclamationmark.circle")
                        Label(model.ready ? "Patched runtime ready" : "Patched runtime required",
                              systemImage: model.ready ? "checkmark.circle.fill" : "wrench")
                    }
                    .font(.callout)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    Text("Patch Packages").font(.headline)
                    Spacer()
                    Button("Import Package…", systemImage: "plus") { importPackage() }
                }
                List(model.packages) { package in
                    Toggle(isOn: Binding(
                        get: { model.selectedPatches.contains(package.id) },
                        set: { value in
                            if value { model.selectedPatches.insert(package.id) } else { model.selectedPatches.remove(package.id) }
                            savedSelection = model.selectedPatches.sorted().joined(separator: ",")
                            checkRuntime()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(package.manifest.name)
                            Text("Wine modules: \(package.manifest.modules.count)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
                .frame(minHeight: 85)

                if let bottle { Text(bottle.folder.path).font(.caption).lineLimit(1).truncationMode(.middle).help(bottle.folder.path) }
                HStack {
                    if let operation = model.operation {
                        ProgressView().controlSize(.small)
                        Text(operation).font(.callout)
                    }
                    Spacer()
                    Button("Prepare Patch") { prepare() }
                        .disabled(model.ready || enabled.isEmpty || PatchStore.crossoverBuild != PatchStore.supportedBuild)
                    Button("Open Launcher") { launch() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!model.ready || bottle?.hasGame != true)
                }
            }
            .padding(22)
            .frame(minWidth: 420)
        }
        .disabled(model.operation != nil)
        .onAppear { refresh(initial: true) }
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
        checkRuntime()
    }

    func checkRuntime() {
        let selected = enabled
        let runtime = try? PatchStore.runtime(for: selected)
        model.ready = runtime.map { PatchStore.patched($0, packages: selected) } ?? false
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

    func prepare() {
        let selectedPackages = enabled
        perform("Preparing the patched runtime…") { try PatchStore.prepare(selectedPackages) }
    }

    func launch() {
        guard let bottle else { return }
        let selectedPackages = enabled
        perform("Opening the launcher…") {
            let runtime = try PatchStore.runtime(for: selectedPackages)
            guard PatchStore.patched(runtime, packages: selectedPackages) else { throw PatchError("Prepare the patched runtime first.") }
            try PatchStore.launch(bottle, runtime: runtime)
        }
    }

    func perform(_ label: String, work: @escaping @Sendable () throws -> Void) {
        model.operation = label
        Task {
            do { try await Task.detached { try work() }.value }
            catch { fail(error) }
            model.operation = nil
            checkRuntime()
        }
    }
}
