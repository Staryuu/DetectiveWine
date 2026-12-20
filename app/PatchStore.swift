import CryptoKit
import Foundation

struct PatchModule: Decodable {
    let file: String
    let destination: String
    let sha256: String
}

struct PatchManifest: Decodable {
    let id: String
    let name: String
    let crossoverBuild: String
    let modules: [PatchModule]
}

struct PatchPackage: Identifiable {
    let manifest: PatchManifest
    let folder: URL
    var id: String { manifest.id }
}

struct PatchError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Bottle: Identifiable {
    let folder: URL
    var id: URL { folder }
    var name: String { folder.lastPathComponent }
    let isARM64: Bool
    private var crossoverKey: String { (isARM64 ? "crossOverPath.arm64." : "crossOverPath.") + folder.path }
    var settingsOnly: Bool { isARM64 || PatchStore.isPreview(crossover) }

    func supports(_ app: URL) -> Bool {
        guard let build = PatchStore.crossoverBuild(app) else { return false }
        if PatchStore.isPreview(app) {
            return !isARM64 || PatchStore.fm.fileExists(atPath: app.appendingPathComponent(PatchStore.wineModules + "aarch64-unix/ntdll.so").path)
        }
        return !isARM64 && PatchStore.accepts(build)
    }

    var crossover: URL {
        get {
            if let path = UserDefaults.standard.string(forKey: crossoverKey) {
                return URL(fileURLWithPath: path)
            }
            let name = isARM64 ? "CrossOver Preview.app" : "CrossOver.app"
            return PatchStore.application(name) ?? URL(fileURLWithPath: "/Applications/" + name)
        }
        nonmutating set { UserDefaults.standard.set(newValue.path, forKey: crossoverKey) }
    }
    var configuration: URL { folder.appendingPathComponent("cxbottle.conf") }
    var gpuInfo: URL { folder.appendingPathComponent("gpuinfo") }
    private let launcher: URL?

    init(folder: URL) {
        self.folder = folder
        let config = try? String(contentsOf: folder.appendingPathComponent("cxbottle.conf"), encoding: .utf8)
        isARM64 = config.map(Self.arm64Configuration) ?? false
        launcher = Self.findLauncher(in: folder)
    }

    static func arm64Configuration(_ text: String) -> Bool {
        text.range(of: #"(?im)^\h*"?WineArch"?\h*=\h*"?arm64"?\h*(?:;[^\r\n]*)?\r?$"#, options: .regularExpression) != nil
    }

    var hasGame: Bool { launcher.map(Self.isFile) ?? false }

    private static func isFile(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeRegular
    }

    private static func findLauncher(in folder: URL) -> URL? {
        let standard = folder.appendingPathComponent("drive_c/Program Files/SilverPalaceLauncherGlobal/Launcher.exe")
        if isFile(standard) { return standard }

        for file in ["system.reg", "user.reg"] {
            guard let registry = try? String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8),
                  let key = registry.range(of: #"\\Uninstall\\SilverPalaceLauncherGlobal]"#, options: .caseInsensitive) else { continue }
            let rest = registry[key.upperBound...]
            let section = rest[..<(rest.range(of: "\n[")?.lowerBound ?? rest.endIndex)]
            for line in section.split(whereSeparator: \.isNewline) {
                let fields = line.split(separator: "\"")
                guard fields.count == 3, ["InstallLocation", "InstallPath", "DisplayIcon"].contains(fields[0]),
                      fields[1] == "=" else { continue }
                let path = fields[2].replacingOccurrences(of: #"\\"#, with: "/")
                guard path.range(of: "^[A-Za-z]:/", options: .regularExpression) != nil,
                      !path.split(separator: "/").contains("..") else { continue }
                let drive = path.prefix(2).lowercased()
                let root = folder.appendingPathComponent("dosdevices/" + drive)
                var candidate = root.appendingPathComponent(String(path.dropFirst(3)))
                if fields[0] != "DisplayIcon" { candidate.appendPathComponent("Launcher.exe") }
                if candidate.lastPathComponent.lowercased() == "launcher.exe", isFile(candidate) { return candidate }
            }
        }
        return nil
    }
}

enum HardwarePreset: String, CaseIterable {
    case minimum = "Minimum", recommended = "Recommended", extreme = "Extreme"

    var names: (cpu: String, gpu: String) {
        switch self {
        case .minimum: ("Intel Core i7-8700", "NVIDIA GeForce GTX 1060")
        case .recommended: ("Intel Core i7-12700", "NVIDIA GeForce RTX 3060")
        case .extreme: ("AMD Ryzen Threadripper PRO 9995WX", "NVIDIA RTX PRO 6000 Blackwell Workstation Edition")
        }
    }
}

struct PatchOptions: Equatable {
    var metalHUD = false
    var disableBrowser = false
    var autoCloseLauncher = false
    var optimizeGPU = false
    var preset: HardwarePreset?

    var standalone: PatchOptions {
        var options = self
        options.preset = nil
        return options
    }

    var settings: [(String, String)] {
        var values = metalHUD ? [("MTL_HUD_ENABLED", "1")] : []
        if disableBrowser { values.append(("DETECTIVEWINE_DISABLE_CEF", "1")) }
        if autoCloseLauncher { values.append(("DETECTIVEWINE_AUTO_CLOSE_LAUNCHER", "1")) }
        if let names = preset?.names {
            values += [("DETECTIVEWINE_CPU_NAME", names.cpu), ("D3DM_DEVICE_DESCRIPTION", names.gpu)]
        }
        return values
    }

    var block: String {
        guard !settings.isEmpty else { return "" }
        let lines = settings.map { "\"\($0.0)\" = \"\($0.1)\"" }.joined(separator: "\n")
        return "\n; DetectiveWine options\n\(lines)\n; End DetectiveWine options\n"
    }

    static func read(_ text: String, in bottle: Bottle? = nil) -> (options: PatchOptions, block: String, extra: String)? {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if !normalized.contains("; DetectiveWine options") {
            // CrossOver can rewrite the environment without comments. Require separate proof of ownership.
            guard let bottle, !normalized.contains("; End DetectiveWine options"),
                  let match = PatchStore.environmentSection.firstMatch(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)),
                  let range = Range(match.range, in: normalized) else { return (PatchOptions(), "", "") }
            let section = String(normalized[range])
            var remaining = section
            var recovered = PatchOptions()
            let cef = #/(?m)^\h*"DETECTIVEWINE_DISABLE_CEF"\h*=\h*"1"\h*(?:\n|$)/#
            let close = #/(?m)^\h*"DETECTIVEWINE_AUTO_CLOSE_LAUNCHER"\h*=\h*"1"\h*(?:\n|$)/#
            if section.contains(cef),
               let registry = try? String(contentsOf: bottle.folder.appendingPathComponent("user.reg"), encoding: .utf8),
               registry.contains(#/(?m)^"DetectiveWine_CEF"=dword:00000001\r?$/#) {
                recovered.disableBrowser = true
                remaining = remaining.replacing(cef, with: "")
            }
            if section.contains(close),
               PatchStore.managedLink(bottle) != nil ||
               (try? String(contentsOf: bottle.folder.appendingPathComponent(PatchStore.shortcutPath), encoding: .utf8))?.contains(PatchStore.closeMarker) == true {
                recovered.autoCloseLauncher = true
                remaining = remaining.replacing(close, with: "")
            }
            return remaining == section ? (PatchOptions(), "", "") : (recovered, section, remaining)
        }
        guard let start = normalized.range(of: "\n; DetectiveWine options\n"),
              let end = normalized.range(of: "; End DetectiveWine options\n", range: start.upperBound..<normalized.endIndex)
        else { return nil }
        // CrossOver can append its own environment variables inside our markers.
        let keys = PatchOptions(metalHUD: true, disableBrowser: true, autoCloseLauncher: true, preset: .minimum)
            .settings.map { $0.0 }
        var block = String(normalized[start])
        var extra = ""
        for line in normalized[start.upperBound..<end.lowerBound].split(separator: "\n") {
            guard let match = line.wholeMatch(of: #/^"([A-Za-z_][A-Za-z0-9_]*)"\h*=\h*"[^"\r\n]*"$/#) else { return nil }
            let key = String(match.1).uppercased()
            if keys.contains(key) || key.hasPrefix("DETECTIVEWINE_") {
                block += line + "\n"
            } else {
                extra += line + "\n"
            }
        }
        if !extra.isEmpty && !normalized[..<start.lowerBound].hasSuffix("\n") {
            extra = "\n" + extra
        }
        block += normalized[end]
        for preset in [nil] + HardwarePreset.allCases.map(Optional.some) {
            let options = PatchOptions(metalHUD: block.contains("MTL_HUD_ENABLED"),
                                       disableBrowser: block.contains("DETECTIVEWINE_DISABLE_CEF"),
                                       autoCloseLauncher: block.contains("DETECTIVEWINE_AUTO_CLOSE_LAUNCHER"),
                                       preset: preset)
            if options.block == block { return (options, String(normalized[start.lowerBound..<end.upperBound]), extra) }
        }
        return nil
    }
}

enum PatchStore {
    static let fm = FileManager.default
    static let home = fm.homeDirectoryForCurrentUser
    static let support = home.appendingPathComponent("Library/Application Support")
    static let state = support.appendingPathComponent("DetectiveWine")
    static let runtimes = state.appendingPathComponent("Runtimes")
    static let imports = state.appendingPathComponent("Patches")
    static let bundled = Bundle.main.resourceURL!.appendingPathComponent("Patches")
    static let applications = [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
    static let testedBuild = "26.3.0.39832"
    static let winePath = "Contents/SharedSupport/CrossOver/bin/wine"
    static let menuPath = "Contents/SharedSupport/CrossOver/bin/cxmenu"
    static let wineModules = "Contents/SharedSupport/CrossOver/lib/wine/"
    static let builtInPatchID = "rosetta-register-nop"
    static let menuEntry = "StartMenu/Silver Palace (DetectiveWine)"
    static let scriptName = ".detectivewine-silver-palace.sh"
    static let scriptHeader = "#!/bin/sh\n# Managed by DetectiveWine.\n"
    static let configMarker = "; DetectiveWine runtime"
    static let configPattern = try! NSRegularExpression(pattern: #"\r?\n(?:\[Wine\]\r?\n)?; DetectiveWine runtime\r?\n"BinPath" = "[^"\r\n]+"\r?\n"LibPath" = "[^"\r\n]+"\r?\n"DllPath" = "<undef>"\r?\n; End DetectiveWine runtime\r?\n"#)
    static let wineSection = try! NSRegularExpression(pattern: #"(?ims)^[\t ]*\[Wine\][\t ]*(?:;[^\r\n]*)?(?:\r?\n|\z).*?(?=^[\t ]*\[|\z)"#)
    static let environmentSection = try! NSRegularExpression(pattern: wineSection.pattern.replacingOccurrences(of: "Wine", with: "EnvironmentVariables"))
    static let graphicsMarker = "; DetectiveWine graphics profile"
    static let graphicsPattern = try! NSRegularExpression(pattern: #"\r?\n(?:\[EnvironmentVariables\]\r?\n)?; DetectiveWine graphics profile\r?\n"D3DM_DEVICE_DESCRIPTION" = "AMD Radeon RX 6600"\r?\n"D3DM_DEVICE_ID" = "0x73ff"\r?\n"D3DM_VENDOR_ID" = "0x1002"\r?\n; End DetectiveWine graphics profile\r?\n"#)

    static func application(_ name: String) -> URL? {
        applications.map { $0.appendingPathComponent(name) }.first { fm.fileExists(atPath: $0.path) }
    }

    static func isPreview(_ app: URL) -> Bool {
        Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleName") as? String == "CrossOver Preview"
    }

    static func accepts(_ build: String?) -> Bool {
        build?.wholeMatch(of: #/26\.3\.0(\.[0-9]+)?/#) != nil
    }

    static func crossoverBuild(_ app: URL) -> String? {
        guard fm.isExecutableFile(atPath: app.appendingPathComponent(winePath).path),
              fm.isExecutableFile(atPath: app.appendingPathComponent(menuPath).path) else { return nil }
        return Bundle(url: app)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    static func children(_ folder: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    }

    static let defaultBottleRoots = [support.appendingPathComponent("CrossOver/Bottles"),
                                     URL(fileURLWithPath: "/Library/Application Support/CrossOver/Bottles")]

    static func bottleRoots() throws -> [URL] {
        let directory = support.appendingPathComponent("CrossOver")
        var roots = defaultBottleRoots
        let file = directory.appendingPathComponent("CrossOver.conf")
        if fm.fileExists(atPath: file.path) {
            let config = try String(contentsOf: file, encoding: .utf8)
            if let match = config.firstMatch(of: #/(?m)^\h*"BottlePath"\h*=\h*"([^"]+)"/#) {
                let path = NSString(string: String(match.1)).expandingTildeInPath
                roots.append(URL(fileURLWithPath: path))
            }
        }
        return roots
    }

    static func bottles(extra: [URL]) -> [Bottle] {
        let roots = (try? bottleRoots()) ?? defaultBottleRoots
        return Set((roots.flatMap(children) + extra).map { $0.resolvingSymlinksInPath() })
            .filter { fm.fileExists(atPath: $0.appendingPathComponent("cxbottle.conf").path) }
            .map(Bottle.init)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func cleanupCandidates(in root: URL, references: String) throws -> [URL] {
        guard fm.fileExists(atPath: root.path) else { return [] }
        guard root.standardizedFileURL.path == root.resolvingSymlinksInPath().path else {
            throw PatchError("The runtime cache is redirected. Check its location before cleaning.")
        }
        let folders = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        return try folders.filter { folder in
            let name = folder.lastPathComponent
            let app = folder.appendingPathComponent("CrossOver.app")
            guard name.wholeMatch(of: #/26\.3\.0(\.[0-9]+)?-[a-f0-9]{64}/#) != nil,
                  !references.localizedCaseInsensitiveContains(name),
                  try folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { return false }
            let files = try fm.contentsOfDirectory(atPath: folder.path)
            guard files.contains("CrossOver.app"), files.allSatisfy({ $0 == "CrossOver.app" || $0 == ".DS_Store" }),
                  try app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else { return false }
            return fm.isExecutableFile(atPath: app.appendingPathComponent(winePath).path)
        }
    }

    static func cleanUnusedRuntimes(extra: [URL]) throws {
        var folders = Set(extra)
        for root in try bottleRoots() {
            if defaultBottleRoots.contains(root) && !fm.fileExists(atPath: root.path) { continue }
            for folder in try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                if fm.fileExists(atPath: folder.appendingPathComponent("cxbottle.conf").path) {
                    folders.insert(folder)
                }
            }
        }
        let references = try folders.map { folder in
            try String(contentsOf: folder.appendingPathComponent("cxbottle.conf"), encoding: .utf8)
        }.joined(separator: "\n")
        let candidates = try cleanupCandidates(in: runtimes, references: references)
        guard !candidates.isEmpty else { return }
        // Wine can keep running after the bottle configuration changes.
        let running = try run("/bin/ps", ["-axww", "-o", "comm="])
        for folder in candidates where !running.localizedCaseInsensitiveContains(folder.lastPathComponent) {
            try fm.trashItem(at: folder, resultingItemURL: nil)
        }
    }

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func read(_ folder: URL) throws -> PatchPackage {
        let manifest = try JSONDecoder().decode(PatchManifest.self, from: Data(contentsOf: folder.appendingPathComponent("manifest.json")))
        guard manifest.id.range(of: "^[a-z0-9][a-z0-9-]{0,63}$", options: .regularExpression) != nil,
              !manifest.name.isEmpty, !manifest.modules.isEmpty else {
            throw PatchError("The patch package manifest is invalid.")
        }
        var destinations: Set<String> = []
        for item in manifest.modules {
            let destination = item.destination.split(separator: "/", omittingEmptySubsequences: false)
            guard !item.file.isEmpty, item.file != ".", item.file != "..", !item.file.contains("/"),
                  item.destination.hasPrefix(wineModules),
                  destination.count == 7,
                  destination[5].range(of: "^[a-z0-9_]+-(unix|windows)$", options: .regularExpression) != nil,
                  destination[6].range(of: "^[a-z0-9_][a-z0-9_.-]*\\.(so|dll|exe|sys|drv)$", options: .regularExpression) != nil,
                  destinations.insert(item.destination).inserted else {
                throw PatchError("A module path is invalid or listed twice.")
            }
            _ = try moduleData(item, in: folder)
        }
        return PatchPackage(manifest: manifest, folder: folder)
    }

    static func moduleData(_ item: PatchModule, in folder: URL) throws -> Data {
        let file = folder.appendingPathComponent(item.file)
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw PatchError("The module \(item.file) must be a regular file.")
        }
        let data = try Data(contentsOf: file)
        guard digest(data) == item.sha256.lowercased() else {
            throw PatchError("The checksum for \(item.file) does not match.")
        }
        return data
    }

    static func packages() -> [PatchPackage] {
        (children(bundled) + children(imports)).compactMap { try? read($0) }.sorted { $0.id < $1.id }
    }

    static func runtime(for packages: [PatchPackage], source: URL, build: String) throws -> URL {
        guard accepts(build) else { throw PatchError("CrossOver 26.3.0 is required.") }
        guard !packages.isEmpty else { throw PatchError("Select at least one patch package.") }
        var modules: [String: String] = [:]
        for package in packages {
            guard package.manifest.crossoverBuild == testedBuild else {
                throw PatchError("\(package.manifest.name) targets a different CrossOver build.")
            }
            for module in package.manifest.modules {
                guard modules.updateValue(module.sha256.lowercased(), forKey: module.destination) == nil else {
                    throw PatchError("Two packages replace \(URL(fileURLWithPath: module.destination).lastPathComponent).")
                }
            }
        }
        let metal = source.appendingPathComponent("Contents/SharedSupport/CrossOver/lib64/apple_gptk/external/D3DMetal.framework/D3DMetal")
            .resolvingSymlinksInPath()
        let modified = try? metal.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
        let key = "signed-v1\n" + source.path + "\n" + String(modified?.timeIntervalSince1970 ?? 0) + "\n" +
            modules.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
        return runtimes.appendingPathComponent("\(build)-\(digest(Data(key.utf8)))/CrossOver.app", isDirectory: true)
    }

    static func patched(_ runtime: URL, packages: [PatchPackage]) -> Bool {
        guard fm.isExecutableFile(atPath: runtime.appendingPathComponent(winePath).path) else { return false }
        return packages.allSatisfy { package in
            package.manifest.modules.allSatisfy { module in
                guard let data = try? Data(contentsOf: runtime.appendingPathComponent(module.destination)) else { return false }
                return digest(data) == module.sha256.lowercased()
            }
        }
    }

    @discardableResult
    static func run(_ executable: String, _ arguments: [String], environment: [String: String]? = nil) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            throw PatchError(message.isEmpty ? "\(executable) exited with status \(process.terminationStatus)." : message)
        }
        return message
    }

    static func signRuntime(_ app: URL) throws {
        guard let executable = Bundle(url: app)?.executableURL else {
            throw PatchError("The runtime has no app executable.")
        }
        let root = app.resolvingSymlinksInPath().path + "/"
        for file in [executable, app.appendingPathComponent("Contents/_CodeSignature/CodeResources")] {
            guard file.resolvingSymlinksInPath().path.hasPrefix(root) else {
                throw PatchError("The signature destination is outside the runtime copy.")
            }
        }
        // Seal the private copy only after replacing the Wine modules.
        try run("/usr/bin/codesign", ["--force", "--sign", "-",
            "--preserve-metadata=identifier,entitlements,flags,runtime,launch-constraints,library-constraints",
            app.path])
        try run("/usr/bin/codesign", ["--verify", "--strict", app.path])
    }

    static func prepare(_ packages: [PatchPackage], source: URL, build: String) throws -> URL {
        guard crossoverBuild(source) == build else {
            throw PatchError("CrossOver changed. Refresh and try again.")
        }
        let runtime = try runtime(for: packages, source: source, build: build)
        func verified() -> Bool {
            patched(runtime, packages: packages) &&
                (try? run("/usr/bin/codesign", ["--verify", "--strict", runtime.path])) != nil
        }
        if verified() { return runtime }
        let parent = runtime.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let stage = parent.appendingPathComponent(".\(UUID().uuidString)")
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        let stagedRuntime = stage.appendingPathComponent("CrossOver.app")
        try run("/bin/cp", ["-cRP", source.path, stagedRuntime.path])
        for package in packages {
            for module in package.manifest.modules {
                let output = stagedRuntime.appendingPathComponent(module.destination)
                let existing = try output.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
                guard existing.isRegularFile == true, existing.isSymbolicLink != true,
                      output.resolvingSymlinksInPath().path.hasPrefix(stagedRuntime.resolvingSymlinksInPath().path + "/") else {
                    throw PatchError("The module destination is unavailable in the CrossOver runtime.")
                }
                let mode = try fm.attributesOfItem(atPath: output.path)[.posixPermissions]
                try moduleData(module, in: package.folder).write(to: output, options: .atomic)
                if let mode { try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: output.path) }
                if module.destination.hasSuffix(".so") {
                    try run("/usr/bin/codesign", ["--verify", output.path])
                }
            }
        }
        try signRuntime(stagedRuntime)
        guard patched(stagedRuntime, packages: packages) else { throw PatchError("The patched runtime failed verification.") }
        if !fm.fileExists(atPath: runtime.path) {
            do { try fm.moveItem(at: stagedRuntime, to: runtime) }
            catch { if !verified() { throw error } }
        } else {
            _ = try fm.replaceItemAt(runtime, withItemAt: stagedRuntime)
        }
        return runtime
    }

    static func runtimeConfiguration(_ runtime: URL) -> String {
        let version = runtime.deletingLastPathComponent().lastPathComponent
        let path = "~/Library/Application Support/DetectiveWine/Runtimes/\(version)/CrossOver.app/Contents/SharedSupport/CrossOver"
        return "\n\(configMarker)\n\"BinPath\" = \"\(path)/bin\"\n\"LibPath\" = \"\(path)/lib\"\n" +
            "\"DllPath\" = \"<undef>\"\n; End DetectiveWine runtime\n"
    }

    static func managedConfiguration(in bottle: Bottle) -> String? {
        guard let contents = try? String(contentsOf: bottle.configuration, encoding: .utf8),
              let match = configPattern.firstMatch(in: contents, range: NSRange(contents.startIndex..., in: contents)),
              let range = Range(match.range, in: contents) else { return nil }
        return String(contents[range]).replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n[Wine]\n", with: "\n")
    }

    static func options(in bottle: Bottle) -> PatchOptions? {
        guard let text = try? String(contentsOf: bottle.configuration, encoding: .utf8),
              !text.contains(graphicsMarker) else { return nil }
        var options = PatchOptions.read(text, in: bottle)?.options
        options?.optimizeGPU = managedGPUInfo(in: bottle) != nil
        return options
    }

    static func managedGPUInfo(in bottle: Bottle) -> Data? {
        let url = bottle.gpuInfo
        guard let attrs = try? fm.attributesOfItem(atPath: url.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size = attrs[.size] as? Int, size < 4096,
              let data = try? Data(contentsOf: url),
              var info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let checksum = info.removeValue(forKey: "DetectiveWine") as? String,
              let payload = try? JSONSerialization.data(withJSONObject: info, options: .sortedKeys),
              checksum == digest(payload) else { return nil }
        info["DetectiveWine"] = checksum
        guard (try? JSONSerialization.data(withJSONObject: info, options: .sortedKeys)) == data else { return nil }
        return data
    }

    static func gpuProfile(for bottle: Bottle) throws -> Data {
        let process = Process()
        process.executableURL = bottle.crossover.appendingPathComponent(winePath)
        let helper = Bundle.main.resourceURL!.appendingPathComponent("GPUInfo.exe")
        process.arguments = ["--bottle", bottle.name, helper.path]
        var environment = ProcessInfo.processInfo.environment
        environment["CX_BOTTLE_PATH"] = bottle.folder.deletingLastPathComponent().path
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              var info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              info["DedicatedVideoMemory"] as? Int == 4 << 30,
              let shared = info["SharedSystemMemory"] as? Int, shared > 0,
              let name = info["Description"] as? String, !name.isEmpty else {
            throw PatchError("Could not read a compatible GPU. Select D3DMetal in CrossOver and try again.")
        }
        info["DetectiveWine"] = digest(try JSONSerialization.data(withJSONObject: info, options: .sortedKeys))
        return try JSONSerialization.data(withJSONObject: info, options: .sortedKeys)
    }

    static let previewHelper = Bundle.main.resourceURL!.appendingPathComponent("PreviewOptions.exe")
    static let closeMarker = " # DetectiveWine Auto Close"
    static let shortcutPath = "desktopdata/cxmenu/StartMenu.C^5E3A_users_crossover_AppData_Roaming_Microsoft_Windows_Start^2BMenu/Programs/SilverPalaceLauncherGlobal/Silver+Palace.lnk"

    static let windowsLink = "drive_c/users/crossover/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/SilverPalaceLauncherGlobal/Silver Palace.lnk"
    static let helperFolder = "drive_c/DetectiveWine"

    static func managedLink(_ bottle: Bottle) -> URL? {
        let root = bottle.folder.appendingPathComponent(helperFolder)
        guard let link = try? Data(contentsOf: bottle.folder.appendingPathComponent(windowsLink)),
              let folders = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return nil }
        return folders.first { folder in
            (try? Data(contentsOf: folder.appendingPathComponent("AutoClose.lnk"))) == link
        }
    }

    static func linkChange(_ bottle: Bottle, enable: Bool) throws -> (original: Data, updated: Data)? {
        let url = bottle.folder.appendingPathComponent(windowsLink)
        if !enable && !fm.fileExists(atPath: url.path) { return nil }
        guard try fm.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType == .typeRegular else {
            throw PatchError("Expected the Silver Palace Windows shortcut.")
        }
        let current = try Data(contentsOf: url)
        var original = current
        let installed = managedLink(bottle)
        if let folder = installed {
            original = try Data(contentsOf: folder.appendingPathComponent("Original.lnk"))
            let helper = try Data(contentsOf: folder.appendingPathComponent("PreviewOptions.exe"))
            guard digest(original + helper) == folder.lastPathComponent else {
                throw PatchError("The saved shortcut or Auto Close helper was modified.")
            }
        }
        if !enable { return current == original ? nil : (current, original) }
        let data = try Data(contentsOf: previewHelper)
        let folder = bottle.folder.appendingPathComponent(helperFolder).appendingPathComponent(digest(original + data))
        let helper = folder.appendingPathComponent("PreviewOptions.exe")
        let generated = folder.appendingPathComponent("AutoClose.lnk")
        guard folder.resolvingSymlinksInPath().path == bottle.folder.resolvingSymlinksInPath()
            .appendingPathComponent(helperFolder).appendingPathComponent(folder.lastPathComponent).path else {
            throw PatchError("The Auto Close folder cannot be a symbolic link.")
        }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        for (file, contents) in [(helper, data), (folder.appendingPathComponent("Original.lnk"), original)] {
            if !fm.fileExists(atPath: file.path) { try contents.write(to: file, options: .withoutOverwriting) }
            guard try Data(contentsOf: file) == contents else { throw PatchError("Auto Close files were modified.") }
        }
        if installed?.path == folder.path { return nil }
        if (try? fm.attributesOfItem(atPath: generated.path)[.type] as? FileAttributeType) == .typeSymbolicLink {
            throw PatchError("The Auto Close shortcut cannot be a symbolic link.")
        }
        try runPreview(bottle, helper, "make-shortcut")
        let updated = try Data(contentsOf: generated)
        guard !updated.isEmpty else { throw PatchError("Failed to create the Auto Close shortcut.") }
        return (current, updated)
    }

    static func legacyShortcutChange(_ bottle: Bottle) throws -> (original: String, updated: String)? {
        let url = bottle.folder.appendingPathComponent(shortcutPath)
        if !fm.fileExists(atPath: url.path) { return nil }
        guard (try? fm.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeRegular,
              fm.isExecutableFile(atPath: url.path),
              let original = try? String(contentsOf: url, encoding: .utf8),
              original.hasPrefix("#!/bin/sh\n") else {
            throw PatchError("The Silver Palace CrossOver shortcut is missing or unsupported.")
        }
        var lines = original.components(separatedBy: "\n")
        if lines.count > 1 && lines[1].hasPrefix("'env' 'CX_BOTTLE_PATH=") && lines[1].hasSuffix("'watch'" + closeMarker) {
            lines.remove(at: 1)
        }
        guard !lines.contains(where: { $0.contains(closeMarker) }) else { throw PatchError("The Auto Close shortcut was edited.") }
        let updated = lines.joined(separator: "\n")
        return original == updated ? nil : (original, updated)
    }

    static func setBrowserDisabled(_ disabled: Bool, in bottle: Bottle) throws {
        try runPreview(bottle, previewHelper, disabled ? "disable-browser" : "restore-browser")
    }

    static func runPreview(_ bottle: Bottle, _ helper: URL, _ action: String) throws {
        guard bottle.supports(bottle.crossover) else { throw PatchError("Choose a compatible CrossOver installation.") }
        var environment = ProcessInfo.processInfo.environment
        environment["CX_BOTTLE_PATH"] = bottle.folder.deletingLastPathComponent().path
        try run(bottle.crossover.appendingPathComponent(winePath).path,
                ["--bottle", bottle.name, helper.path, action],
                environment: environment)
    }

    static func setRuntimeConfiguration(_ block: String, in bottle: Bottle, options: PatchOptions = .init()) throws {
        let file = bottle.configuration
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw PatchError("The bottle configuration must be a regular file.")
        }
        let original = try String(contentsOf: file, encoding: .utf8)
        guard Bottle.arm64Configuration(original) == bottle.isARM64 else {
            throw PatchError("Bottle architecture changed. Refresh the bottle list and try again.")
        }
        if bottle.settingsOnly && (!block.isEmpty || options != options.standalone) {
            throw PatchError("Preview and ARM64 do not support the Intel runtime or CPU and GPU masking.")
        }
        var updated = original
        func formatted(_ text: String) -> String {
            original.contains("\r\n") ? text.replacingOccurrences(of: "\n", with: "\r\n") : text
        }
        let environmentHeader = "\n[EnvironmentVariables] ; DetectiveWine"
        let parsed = PatchOptions.read(original, in: bottle)
        if let old = parsed, !old.block.isEmpty {
            let standalone = formatted(environmentHeader + old.block)
            if old.extra.isEmpty && updated.hasSuffix(standalone) {
                updated.removeLast(standalone.count)
            } else {
                updated = updated.replacingOccurrences(of: formatted(old.block), with: formatted(old.extra))
            }
        }
        updated = configPattern.stringByReplacingMatches(in: updated, range: NSRange(updated.startIndex..., in: updated), withTemplate: "")
        updated = graphicsPattern.stringByReplacingMatches(in: updated, range: NSRange(updated.startIndex..., in: updated), withTemplate: "")
        guard !updated.contains(configMarker), !updated.contains(graphicsMarker), !updated.contains("; DetectiveWine options") else {
            throw PatchError("The DetectiveWine settings in the bottle configuration were edited.")
        }
        for (key, _) in options.settings where updated.range(of: #"(?im)^\h*"?\#(key)"?\h*="#, options: .regularExpression) != nil {
            throw PatchError("\(key) is already configured in this bottle.")
        }
        func insert(_ settings: String, section: NSRegularExpression, header: String) {
            guard !settings.isEmpty else { return }
            let range = section.firstMatch(in: updated, range: NSRange(updated.startIndex..., in: updated))
                .flatMap { Range($0.range, in: updated) }
            updated.insert(contentsOf: formatted(range == nil ? header + settings : settings), at: range?.upperBound ?? updated.endIndex)
        }
        insert(block, section: wineSection, header: "\n[Wine]")
        insert(options.block, section: environmentSection, header: environmentHeader)
        let oldOptions = parsed?.options ?? PatchOptions()
        let hadRuntime = original.contains(configMarker)
        let previous = hadRuntime || oldOptions.preset != nil ? PatchOptions() : oldOptions
        let next = bottle.settingsOnly ? options : PatchOptions()
        let shortcut = bottle.folder.appendingPathComponent(shortcutPath)
        let link = bottle.folder.appendingPathComponent(windowsLink)
        let change = previous.autoCloseLauncher || next.autoCloseLauncher ? try legacyShortcutChange(bottle) : nil
        let linkUpdate = previous.autoCloseLauncher || next.autoCloseLauncher ? try linkChange(bottle, enable: next.autoCloseLauncher) : nil
        let browserChanged = previous.disableBrowser != next.disableBrowser
        if browserChanged && hadRuntime {
            throw PatchError("Remove the old runtime patch and restart the bottle before disabling the browser.")
        }
        let managed = managedGPUInfo(in: bottle)
        var created: Data?
        if options.optimizeGPU && managed == nil {
            guard (try? fm.attributesOfItem(atPath: bottle.gpuInfo.path)) == nil else {
                throw PatchError("This bottle already has a custom gpuinfo file. Disable Optimize GPU Memory to keep it.")
            }
            if bottle.settingsOnly && original.contains(configMarker) {
                throw PatchError("Remove the old runtime patch and restart the bottle before enabling GPU optimization.")
            }
            let data = try gpuProfile(for: bottle)
            try data.write(to: bottle.gpuInfo, options: .withoutOverwriting)
            created = data
        }
        var browserApplied = false
        var shortcutApplied = false
        var linkApplied = false
        do {
            if browserChanged {
                try setBrowserDisabled(next.disableBrowser, in: bottle)
                browserApplied = true
            }
            if let change {
                guard try String(contentsOf: shortcut, encoding: .utf8) == change.original else {
                    throw PatchError("CrossOver changed the shortcut. Refresh and try again.")
                }
                try change.updated.write(to: shortcut, atomically: true, encoding: .utf8)
                shortcutApplied = true
            }
            if let linkUpdate {
                guard try Data(contentsOf: link) == linkUpdate.original else {
                    throw PatchError("Silver Palace changed its shortcut. Refresh and try again.")
                }
                try linkUpdate.updated.write(to: link, options: .atomic)
                linkApplied = true
            }
            guard try String(contentsOf: file, encoding: .utf8) == original else {
                throw PatchError("CrossOver changed the bottle configuration. Refresh and try again.")
            }
            if updated != original {
                try updated.write(to: file, atomically: true, encoding: .utf8)
            }
        } catch {
            if linkApplied, let linkUpdate, try Data(contentsOf: link) == linkUpdate.updated {
                try linkUpdate.original.write(to: link, options: .atomic)
            }
            if shortcutApplied, let change, try String(contentsOf: shortcut, encoding: .utf8) == change.updated {
                try change.original.write(to: shortcut, atomically: true, encoding: .utf8)
            }
            if browserApplied { try setBrowserDisabled(previous.disableBrowser, in: bottle) }
            if let created, managedGPUInfo(in: bottle) == created { try fm.removeItem(at: bottle.gpuInfo) }
            throw error
        }
        if !options.optimizeGPU, let managed, managedGPUInfo(in: bottle) == managed {
            try fm.removeItem(at: bottle.gpuInfo)
        }
    }

    static func managedScript(in bottle: Bottle) -> String? {
        let script = bottle.folder.appendingPathComponent(scriptName)
        guard let values = try? script.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let text = try? String(contentsOf: script, encoding: .utf8), text.hasPrefix(scriptHeader) else { return nil }
        return text
    }

    static func menu(_ bottle: Bottle, _ arguments: [String]) throws {
        guard bottle.supports(bottle.crossover) else { throw PatchError("CrossOver was not found.") }
        var environment = ProcessInfo.processInfo.environment
        environment["CX_BOTTLE_PATH"] = bottle.folder.deletingLastPathComponent().path
        let tool = bottle.crossover.appendingPathComponent(menuPath)
        try run(tool.path, ["--bottle", bottle.name] + arguments, environment: environment)
    }

    static func install(_ packages: [PatchPackage], in bottle: Bottle, options: PatchOptions, build: String) throws {
        guard bottle.hasGame else { throw PatchError("The Silver Palace launcher was not found.") }
        guard bottle.supports(bottle.crossover), crossoverBuild(bottle.crossover) == build else {
            throw PatchError("Choose a compatible CrossOver installation.")
        }
        var block = ""
        if !bottle.settingsOnly {
            let runtime = try prepare(packages, source: bottle.crossover, build: build)
            block = runtimeConfiguration(runtime)
        }
        try setRuntimeConfiguration(block, in: bottle, options: options)
        try removeLegacyShortcut(from: bottle)
    }

    static func remove(from bottle: Bottle) throws {
        try setRuntimeConfiguration("", in: bottle)
        try removeLegacyShortcut(from: bottle)
    }

    static func removeLegacyShortcut(from bottle: Bottle) throws {
        guard managedScript(in: bottle) != nil else { return }
        try menu(bottle, ["--uninstall", "--uninstall-filter", menuEntry])
        try menu(bottle, ["--delete", "--delete-filter", menuEntry])
        try fm.removeItem(at: bottle.folder.appendingPathComponent(scriptName))
    }
}
