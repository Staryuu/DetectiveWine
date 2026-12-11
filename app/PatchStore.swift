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
    var hasGame: Bool { FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.launcherFile).path) }
    static let launcherFile = "drive_c/Program Files/SilverPalaceLauncherGlobal/Launcher.exe"
}

enum PatchStore {
    static let fm = FileManager.default
    static let home = fm.homeDirectoryForCurrentUser
    static let support = home.appendingPathComponent("Library/Application Support")
    static let state = support.appendingPathComponent("DetectiveWine")
    static let imports = state.appendingPathComponent("Patches")
    static let bundled = Bundle.main.resourceURL!.appendingPathComponent("Patches")
    static let applications = [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")]
    static let supportedBuild = "26.3.0.39832"
    static let winePath = "Contents/SharedSupport/CrossOver/bin/wine"
    static let wineModules = "Contents/SharedSupport/CrossOver/lib/wine/"
    static let builtInPatchID = "rosetta-register-nop"
    static let menuEntry = "StartMenu/Silver Palace (DetectiveWine)"
    static let shortcutName = "Silver Palace (DetectiveWine)"
    static let scriptName = ".detectivewine-silver-palace.sh"
    static let scriptHeader = "#!/bin/sh\n# Managed by DetectiveWine.\n"

    static func application(_ name: String) -> URL? {
        applications.map { $0.appendingPathComponent(name) }.first { fm.fileExists(atPath: $0.path) }
    }

    static var crossover: URL? { application("CrossOver.app") }
    static var crossoverBuild: String? {
        crossover.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: "CFBundleVersion") as? String }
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

    static func importPackage(_ folder: URL) throws -> PatchPackage {
        let package = try read(folder)
        guard package.manifest.crossoverBuild == supportedBuild else {
            throw PatchError("This package targets a different CrossOver build.")
        }
        let target = imports.appendingPathComponent(package.id)
        guard !fm.fileExists(atPath: target.path), !fm.fileExists(atPath: bundled.appendingPathComponent(package.id).path) else {
            throw PatchError("Package ID \(package.id) is already installed.")
        }
        try fm.createDirectory(at: imports, withIntermediateDirectories: true)
        let stage = imports.appendingPathComponent(".\(UUID().uuidString)")
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        try fm.copyItem(at: folder.appendingPathComponent("manifest.json"), to: stage.appendingPathComponent("manifest.json"))
        for item in package.manifest.modules {
            try moduleData(item, in: folder).write(to: stage.appendingPathComponent(item.file))
        }
        _ = try read(stage)
        try fm.moveItem(at: stage, to: target)
        return try read(target)
    }

    static func packages() -> [PatchPackage] {
        (children(bundled) + children(imports)).compactMap { try? read($0) }.sorted { $0.id < $1.id }
    }

    static func runtime(for packages: [PatchPackage]) throws -> URL {
        guard !packages.isEmpty else { throw PatchError("Select at least one patch package.") }
        var modules: [String: String] = [:]
        for package in packages {
            guard package.manifest.crossoverBuild == supportedBuild else {
                throw PatchError("\(package.manifest.name) targets a different CrossOver build.")
            }
            for module in package.manifest.modules {
                guard modules.updateValue(module.sha256.lowercased(), forKey: module.destination) == nil else {
                    throw PatchError("Two packages replace \(URL(fileURLWithPath: module.destination).lastPathComponent).")
                }
            }
        }
        let key = modules.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: "\n")
        return state.appendingPathComponent("Runtimes/\(supportedBuild)-\(digest(Data(key.utf8)))/CrossOver.app")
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
            throw PatchError(String(data: error, encoding: .utf8) ?? "\(executable) failed.")
        }
    }

    static func prepare(_ packages: [PatchPackage]) throws {
        guard let stock = crossover, crossoverBuild == supportedBuild else {
            throw PatchError("CrossOver build \(supportedBuild) is required.")
        }
        let runtime = try runtime(for: packages)
        if patched(runtime, packages: packages) { return }
        let parent = runtime.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let stage = parent.appendingPathComponent(".\(UUID().uuidString)")
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        let stagedRuntime = stage.appendingPathComponent("CrossOver.app")
        try run("/bin/cp", ["-cRP", stock.path, stagedRuntime.path])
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
    }

    static func launcherScript(for bottle: Bottle, runtime: URL) -> String {
        func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let arguments = [runtime.appendingPathComponent(winePath).path, "--bottle", bottle.name, "--no-update",
                         "--workdir", #"C:\Program Files\SilverPalaceLauncherGlobal"#,
                         "--cx-app", #"C:\Program Files\SilverPalaceLauncherGlobal\Launcher.exe"#]
        let root = quote(bottle.folder.deletingLastPathComponent().path)
        return scriptHeader +
            "unset CX_INITIALIZED CX_BOTTLE CX_BOTTLE_LOCKED CX_ROOT WINEPREFIX WINELOADER WINEDLLPATH WINESERVER\n" +
            "export CX_BOTTLE_PATH=\(root)\n" +
            "exec " + arguments.map(quote).joined(separator: " ") + "\n"
    }

    static func managedScript(in bottle: Bottle) -> String? {
        let script = bottle.folder.appendingPathComponent(scriptName)
        guard let values = try? script.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let text = try? String(contentsOf: script, encoding: .utf8), text.hasPrefix(scriptHeader) else { return nil }
        return text
    }

    static func registered(in bottle: Bottle) -> Bool {
        let menu = bottle.folder.appendingPathComponent("desktopdata/cxmenu/cxmenu_macosx.plist")
        guard let text = try? String(contentsOf: menu, encoding: .utf8) else { return false }
        return text.contains("<string>\(menuEntry)</string>") && text.contains(scriptName)
    }

    static func menu(_ bottle: Bottle, _ arguments: [String]) throws {
        guard let stock = crossover else { throw PatchError("CrossOver was not found.") }
        var environment = ProcessInfo.processInfo.environment
        environment["CX_BOTTLE_PATH"] = bottle.folder.deletingLastPathComponent().path
        let tool = stock.appendingPathComponent("Contents/SharedSupport/CrossOver/bin/cxmenu")
        try run(tool.path, ["--bottle", bottle.name] + arguments, environment: environment)
    }

    static func install(_ packages: [PatchPackage], in bottle: Bottle) throws {
        guard bottle.hasGame else { throw PatchError("The Silver Palace launcher was not found.") }
        let script = bottle.folder.appendingPathComponent(scriptName)
        let previous = managedScript(in: bottle)
        if (try? script.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true ||
            (fm.fileExists(atPath: script.path) && previous == nil) {
            throw PatchError("The DetectiveWine launcher path is already in use.")
        }
        try prepare(packages)
        let runtime = try runtime(for: packages)
        let launcher = launcherScript(for: bottle, runtime: runtime)
        try launcher.write(to: script, atomically: true, encoding: .utf8)
        do {
            try menu(bottle, ["--create", menuEntry, "--description", shortcutName,
                              "--type", "raw", "--command", #"/bin/sh "${WINEPREFIX}/.detectivewine-silver-palace.sh""#, "--install"])
            guard registered(in: bottle) else { throw PatchError("CrossOver did not register the DetectiveWine shortcut.") }
        } catch {
            if let previous {
                try previous.write(to: script, atomically: true, encoding: .utf8)
            } else {
                try? remove(from: bottle)
            }
            throw error
        }
    }

    static func remove(from bottle: Bottle) throws {
        guard managedScript(in: bottle) != nil else { return }
        try menu(bottle, ["--uninstall", "--uninstall-filter", menuEntry])
        try menu(bottle, ["--delete", "--delete-filter", menuEntry])
        try fm.removeItem(at: bottle.folder.appendingPathComponent(scriptName))
    }
}
