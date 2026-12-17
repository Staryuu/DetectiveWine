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
    private var crossoverKey: String { "crossOverPath." + folder.path }
    var crossover: URL {
        get {
            if let path = UserDefaults.standard.string(forKey: crossoverKey) {
                return URL(fileURLWithPath: path)
            }
            return PatchStore.application("CrossOver.app") ?? URL(fileURLWithPath: "/Applications/CrossOver.app")
        }
        nonmutating set { UserDefaults.standard.set(newValue.path, forKey: crossoverKey) }
    }
    var configuration: URL { folder.appendingPathComponent("cxbottle.conf") }
    var gpuInfo: URL { folder.appendingPathComponent("gpuinfo") }
    private let launcher: URL?

    init(folder: URL) {
        self.folder = folder
        launcher = Self.findLauncher(in: folder)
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

    static func read(_ text: String) -> (options: PatchOptions, block: String, extra: String)? {
        guard text.contains("; DetectiveWine options") else { return (PatchOptions(), "", "") }
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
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

    static func bottles(extra: [URL]) -> [Bottle] {
        let directory = support.appendingPathComponent("CrossOver")
        var roots = [directory.appendingPathComponent("Bottles"),
                     URL(fileURLWithPath: "/Library/Application Support/CrossOver/Bottles")]
        if let config = try? String(contentsOf: directory.appendingPathComponent("CrossOver.conf"), encoding: .utf8),
           let line = config.split(separator: "\n").first(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("\"BottlePath\"") }),
           let path = line.split(separator: "\"").last, path != "BottlePath" {
            roots.append(URL(fileURLWithPath: NSString(string: String(path)).expandingTildeInPath))
        }
        return Set((roots.flatMap(children) + extra).map { $0.resolvingSymlinksInPath() })
            .filter { fm.fileExists(atPath: $0.appendingPathComponent("cxbottle.conf").path) }
            .map(Bottle.init)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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
        let key = source.path + "\n" + String(modified?.timeIntervalSince1970 ?? 0) + "\n" +
            modules.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
        return state.appendingPathComponent("Runtimes/\(build)-\(digest(Data(key.utf8)))/CrossOver.app")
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

    static func run(_ executable: String, _ arguments: [String], environment: [String: String]? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment
        let output = Pipe()
        process.standardError = output
        try process.run()
        let error = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(decoding: error, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw PatchError(message.isEmpty ? "\(executable) exited with status \(process.terminationStatus)." : message)
        }
    }

    static func prepare(_ packages: [PatchPackage], source: URL, build: String) throws -> URL {
        guard crossoverBuild(source) == build else {
            throw PatchError("CrossOver changed. Refresh and try again.")
        }
        let runtime = try runtime(for: packages, source: source, build: build)
        if patched(runtime, packages: packages) { return runtime }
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
        guard patched(stagedRuntime, packages: packages) else { throw PatchError("The patched runtime failed verification.") }
        if !fm.fileExists(atPath: runtime.path) {
            do { try fm.moveItem(at: stagedRuntime, to: runtime) }
            catch { if !patched(runtime, packages: packages) { throw error } }
        } else if !patched(runtime, packages: packages) {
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
        var options = PatchOptions.read(text)?.options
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

    static func setRuntimeConfiguration(_ block: String, in bottle: Bottle, options: PatchOptions = .init()) throws {
        let file = bottle.configuration
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw PatchError("The bottle configuration must be a regular file.")
        }
        let original = try String(contentsOf: file, encoding: .utf8)
        var updated = original
        func formatted(_ text: String) -> String {
            original.contains("\r\n") ? text.replacingOccurrences(of: "\n", with: "\r\n") : text
        }
        let environmentHeader = "\n[EnvironmentVariables] ; DetectiveWine"
        if let old = PatchOptions.read(original), !old.block.isEmpty {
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
        let managed = managedGPUInfo(in: bottle)
        var created: Data?
        if options.optimizeGPU && managed == nil {
            guard (try? fm.attributesOfItem(atPath: bottle.gpuInfo.path)) == nil else {
                throw PatchError("This bottle already has a custom gpuinfo file. Disable Optimize GPU Memory to keep it.")
            }
            let data = try gpuProfile(for: bottle)
            try data.write(to: bottle.gpuInfo, options: .withoutOverwriting)
            created = data
        }
        do {
            guard try String(contentsOf: file, encoding: .utf8) == original else {
                throw PatchError("CrossOver changed the bottle configuration. Refresh and try again.")
            }
            if updated != original {
                try updated.write(to: file, atomically: true, encoding: .utf8)
            }
        } catch {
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
        guard accepts(crossoverBuild(bottle.crossover)) else { throw PatchError("CrossOver was not found.") }
        var environment = ProcessInfo.processInfo.environment
        environment["CX_BOTTLE_PATH"] = bottle.folder.deletingLastPathComponent().path
        let tool = bottle.crossover.appendingPathComponent(menuPath)
        try run(tool.path, ["--bottle", bottle.name] + arguments, environment: environment)
    }

    static func install(_ packages: [PatchPackage], in bottle: Bottle, options: PatchOptions, build: String) throws {
        guard bottle.hasGame else { throw PatchError("The Silver Palace launcher was not found.") }
        let runtime = try prepare(packages, source: bottle.crossover, build: build)
        try setRuntimeConfiguration(runtimeConfiguration(runtime), in: bottle, options: options)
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
