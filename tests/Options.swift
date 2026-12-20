import Foundation

@main
struct OptionsTest {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bottle = Bottle(folder: folder)
        let drive = folder.appendingPathComponent("dosdevices/d:")
        let games = folder.appendingPathComponent("External/Games/My Silver Palace")
        let launcher = games.appendingPathComponent("Launcher.exe")
        try FileManager.default.createDirectory(at: games, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: drive.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: drive, withDestinationURL: folder.appendingPathComponent("External"))
        try Data().write(to: launcher)
        let registry = folder.appendingPathComponent("system.reg")
        let entry = #"""
        [Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\SilverPalaceLauncherGlobal] 123
        "InstallLocation"="D:\\Games\\My Silver Palace"
        """#
        try entry.write(to: registry, atomically: true, encoding: .utf8)
        let installed = Bottle(folder: folder)
        assert(installed.hasGame)
        try entry.replacingOccurrences(of: "SilverPalaceLauncherGlobal", with: "Other").write(to: registry, atomically: true, encoding: .utf8)
        assert(!Bottle(folder: folder).hasGame)
        try FileManager.default.removeItem(at: launcher)
        assert(!installed.hasGame)
        let standard = folder.appendingPathComponent("drive_c/Program Files/SilverPalaceLauncherGlobal/Launcher.exe")
        try FileManager.default.createDirectory(at: standard.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: standard)
        assert(Bottle(folder: folder).hasGame)
        let other = Bottle(folder: folder.appendingPathComponent("Other"))
        let originalSource = other.crossover
        let gptk = folder.appendingPathComponent("CrossOver GPTK.app")
        defer { UserDefaults.standard.removeObject(forKey: "crossOverPath." + folder.path) }
        bottle.crossover = gptk
        assert(Bottle(folder: folder).crossover.path == gptk.path)
        assert(other.crossover == originalSource)
        assert(PatchStore.crossoverBuild(gptk) == nil)
        let module = PatchModule(file: "test.dll", destination: "test.dll", sha256: "abc")
        let manifest = PatchManifest(id: "test", name: "Test", crossoverBuild: PatchStore.testedBuild, modules: [module])
        let packages = [PatchPackage(manifest: manifest, folder: folder)]
        let stockRuntime = try PatchStore.runtime(for: packages, source: originalSource, build: PatchStore.testedBuild)
        let gptkRuntime = try PatchStore.runtime(for: packages, source: bottle.crossover, build: PatchStore.testedBuild)
        assert(stockRuntime != gptkRuntime)
        let alternate = try PatchStore.runtime(for: packages, source: originalSource, build: "26.3.0.40000")
        assert(alternate != stockRuntime)
        assert(PatchStore.accepts("26.3.0"))
        for build in ["26.3.1.39832", "26.3.00.39832", "26.3.0.beta", "26.3.0.1.2"] {
            assert(!PatchStore.accepts(build))
        }
        let metal = gptk.appendingPathComponent("Contents/SharedSupport/CrossOver/lib64/apple_gptk/external/D3DMetal.framework/D3DMetal")
        try FileManager.default.createDirectory(at: metal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: metal)
        let updated = try PatchStore.runtime(for: packages, source: gptk, build: PatchStore.testedBuild)
        assert(updated != gptkRuntime)
        let runtime = PatchStore.runtimeConfiguration(gptkRuntime)
        for original in ["[Bottle]\n", "[EnvironmentVariables]\n\"WINEMSYNC\" = \"1\"\n", "[EnvironmentVariables]\r\n\"WINEMSYNC\" = \"1\"\r\n[Wine]\r\n"] {
            try original.write(to: bottle.configuration, atomically: true, encoding: .utf8)
            for preset: HardwarePreset? in [nil, .minimum, .recommended, .extreme, nil, .minimum] {
                for (hud, disabled, close) in [(true, false, false), (true, true, true), (false, true, false),
                                               (false, false, true), (false, false, true), (false, false, false)] {
                    let options = PatchOptions(metalHUD: hud, disableBrowser: disabled, autoCloseLauncher: close, preset: preset)
                    try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: options)
                    assert(PatchStore.options(in: bottle) == options)
                    assert(PatchStore.managedConfiguration(in: bottle) == runtime)
                    let config = try String(contentsOf: bottle.configuration, encoding: .utf8)
                    assert(config.contains(#""DETECTIVEWINE_DISABLE_CEF" = "1""#) == disabled)
                    assert(config.contains(#""DETECTIVEWINE_AUTO_CLOSE_LAUNCHER" = "1""#) == close)
                    if let preset {
                        let keys = options.settings.map { $0.0 }
                        assert(keys.suffix(2) == ["DETECTIVEWINE_CPU_NAME", "D3DM_DEVICE_DESCRIPTION"])
                        assert(options.block.contains(preset.names.cpu) && options.block.contains(preset.names.gpu))
                    } else {
                        assert(!config.contains("DETECTIVEWINE_CPU_NAME"))
                        assert(!config.contains("D3DM_DEVICE_DESCRIPTION"))
                    }
                }
            }
            try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: PatchOptions(disableBrowser: true, autoCloseLauncher: true))
            try PatchStore.setRuntimeConfiguration("", in: bottle)
            let restored = try String(contentsOf: bottle.configuration, encoding: .utf8)
            assert(restored == original)
        }
        let options = PatchOptions(metalHUD: true, disableBrowser: true, autoCloseLauncher: true, preset: .recommended)
        let extra = "\"D3DM_ENABLE_METALFX\" = \"0\"\n\"DXMT_ENABLE_NVEXT\" = \"0\"\n"
        let header = "[EnvironmentVariables]\n"
        let edited = header + options.block.replacingOccurrences(of: "; End", with: extra + "; End")
        for newline in ["\n", "\r\n"] {
            try edited.replacingOccurrences(of: "\n", with: newline).write(to: bottle.configuration, atomically: true, encoding: .utf8)
            assert(PatchStore.options(in: bottle) == options)
            try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: options)
            assert(PatchStore.options(in: bottle) == options)
            try PatchStore.setRuntimeConfiguration("", in: bottle)
            let restored = try String(contentsOf: bottle.configuration, encoding: .utf8)
            assert(restored == (header + extra).replacingOccurrences(of: "\n", with: newline))
        }
        assert(PatchOptions.read(edited.replacingOccurrences(of: "\"1\"", with: "\"0\"")) == nil)
        for (key, _) in options.settings {
            let custom = "[EnvironmentVariables]\n\"\(key)\" = \"0\"\n"
            try custom.write(to: bottle.configuration, atomically: true, encoding: .utf8)
            do {
                try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: options)
                assertionFailure("Expected a conflict")
            } catch is PatchError {}
            let unchanged = try String(contentsOf: bottle.configuration, encoding: .utf8)
            assert(unchanged == custom)
        }

        let wine = gptk.appendingPathComponent(PatchStore.winePath)
        try FileManager.default.createDirectory(at: wine.deletingLastPathComponent(), withIntermediateDirectories: true)
        let stub = #"""
        #!/bin/sh
        echo '{"LUID":1012,"VendorId":4098,"DeviceId":26287,"SubSysId":0,"Revision":0,"DedicatedVideoMemory":4294967296,"DedicatedSystemMemory":0,"SharedSystemMemory":14302248960,"Description":"AMD Compatibility Mode"}'
        """#
        try stub.write(to: wine, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: wine.path)
        let original = "[Bottle]\n"
        try original.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        let gpu = PatchOptions(metalHUD: true, optimizeGPU: true)
        try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: gpu)
        let profile = try Data(contentsOf: bottle.gpuInfo)
        assert(PatchStore.options(in: bottle) == gpu)
        let fields = try JSONSerialization.jsonObject(with: profile) as! [String: Any]
        assert(fields["DedicatedVideoMemory"] as? Int == 4294967296)
        assert(fields["SharedSystemMemory"] as? Int == 14302248960)
        try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: gpu)
        try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: PatchOptions(metalHUD: true))
        assert(!FileManager.default.fileExists(atPath: bottle.gpuInfo.path))
        try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: gpu)
        try PatchStore.remove(from: bottle)
        assert(!FileManager.default.fileExists(atPath: bottle.gpuInfo.path))

        let armConfig = "[Bottle]\r\n\"WineArch\" = \"arm64\"\r\n[EnvironmentVariables]\r\n\"CX_X86_EMULATOR\" = \"crossarch\"\r\n"
        try armConfig.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        let arm = Bottle(folder: folder)
        assert(arm.isARM64 && arm.settingsOnly && arm.crossover.lastPathComponent == "CrossOver Preview.app")
        assert(!arm.supports(gptk))
        let preview = folder.appendingPathComponent("Renamed.app")
        let contents = preview.appendingPathComponent("Contents")
        let fm = FileManager.default
        let sample = folder.appendingPathComponent("Signed.app")
        let binary = sample.appendingPathComponent("Contents/MacOS/Sample")
        try fm.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: binary)
        let metadata = ["CFBundleIdentifier": "local.detectivewine.fixture", "CFBundleExecutable": "Sample",
                        "CFBundlePackageType": "APPL", "CFBundleVersion": "1"]
        try PropertyListEncoder().encode(metadata).write(to: sample.appendingPathComponent("Contents/Info.plist"))
        let resource = sample.appendingPathComponent("Contents/Resources/test")
        try fm.createDirectory(at: resource.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: resource)
        try PatchStore.run("/usr/bin/codesign", ["--force", "--sign", "-", sample.path])
        try Data([2]).write(to: resource)
        let verify = ["--verify", "--strict", sample.path]
        assert((try? PatchStore.run("/usr/bin/codesign", verify)) == nil)
        try PatchStore.signRuntime(sample)
        try PatchStore.run("/usr/bin/codesign", verify)
        let sealed = try Data(contentsOf: resource)
        assert(sealed == Data([2]))

        let cache = folder.resolvingSymlinksInPath().appendingPathComponent("Runtimes")
        func cachedCopy(_ name: String) throws -> URL {
            let entry = cache.appendingPathComponent(name, isDirectory: true)
            let executable = entry.appendingPathComponent("CrossOver.app/" + PatchStore.winePath)
            try fm.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: wine, to: executable)
            return entry
        }
        let active = try cachedCopy(stockRuntime.deletingLastPathComponent().lastPathComponent)
        let unused = try cachedCopy(gptkRuntime.deletingLastPathComponent().lastPathComponent)
        _ = try cachedCopy("unknown")
        let custom = try cachedCopy(alternate.deletingLastPathComponent().lastPathComponent)
        try Data().write(to: custom.appendingPathComponent("notes.txt"))
        let link = cache.appendingPathComponent(updated.deletingLastPathComponent().lastPathComponent)
        try fm.createSymbolicLink(at: link, withDestinationURL: unused)
        let refs = PatchStore.runtimeConfiguration(stockRuntime)
        let candidates = try PatchStore.cleanupCandidates(in: cache, references: refs)
        assert(candidates.map { $0.resolvingSymlinksInPath().path } == [unused.resolvingSymlinksInPath().path])
        let afterUpdate = try PatchStore.cleanupCandidates(in: cache, references: runtime)
        assert(afterUpdate.map(\.lastPathComponent) == [active.lastPathComponent])
        let afterRemoval = try PatchStore.cleanupCandidates(in: cache, references: "")
        assert(Set(afterRemoval.map(\.lastPathComponent)) == [active.lastPathComponent, unused.lastPathComponent])
        let busy = try PatchStore.cleanupCandidates(in: cache, references: active.path + "\n" + unused.path)
        assert(busy.isEmpty)

        for path in [PatchStore.winePath, PatchStore.menuPath] {
            let tool = preview.appendingPathComponent(path)
            try fm.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: wine, to: tool)
        }
        let info = ["CFBundleName": "CrossOver Preview", "CFBundleVersion": "27.0.0.41428", "CFBundlePackageType": "APPL"]
        try PropertyListEncoder().encode(info).write(to: contents.appendingPathComponent("Info.plist"))
        assert(bottle.supports(preview) && !arm.supports(preview))
        let moduleURL = preview.appendingPathComponent(PatchStore.wineModules + "aarch64-unix/ntdll.so")
        try fm.createDirectory(at: moduleURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: moduleURL)
        arm.crossover = preview
        defer { UserDefaults.standard.removeObject(forKey: "crossOverPath.arm64." + folder.path) }
        assert(arm.supports(preview) && bottle.crossover.path == gptk.path)
        for (target, block, settings) in [(bottle, runtime, gpu), (arm, runtime, gpu), (arm, "", options)] {
            do {
                try PatchStore.setRuntimeConfiguration(block, in: target, options: settings)
                assertionFailure("Unexpected ARM64 runtime or Intel settings")
            } catch is PatchError {}
        }
        try PatchStore.install(packages, in: arm, options: gpu, build: "27.0.0.41428")
        assert(PatchStore.managedConfiguration(in: arm) == nil && PatchStore.options(in: arm) == gpu)
        try PatchStore.remove(from: arm)
        let restoredArm = try String(contentsOf: arm.configuration, encoding: .utf8)
        assert(restoredArm == armConfig && !fm.fileExists(atPath: arm.gpuInfo.path))
        let previewWine = preview.appendingPathComponent(PatchStore.winePath)
        let browserStub = """
        #!/bin/sh
        printf '%s\\n' "$4" >> "$CX_BOTTLE_PATH/$2/browser.log"
        """
        try browserStub.write(to: previewWine, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: previewWine.path)
        try armConfig.write(to: arm.configuration, atomically: true, encoding: .utf8)
        let browser = PatchOptions(disableBrowser: true)
        try PatchStore.install([], in: arm, options: browser, build: "27.0.0.41428")
        assert(PatchStore.options(in: arm) == browser)
        try PatchStore.remove(from: arm)
        let log = try String(contentsOf: folder.appendingPathComponent("browser.log"), encoding: .utf8)
        assert(log == "disable-browser\nrestore-browser\n")
        let shortcut = folder.appendingPathComponent(PatchStore.shortcutPath)
        try fm.createDirectory(at: shortcut.deletingLastPathComponent(), withIntermediateDirectories: true)
        let command = "exec wine --start \"C:/Programs/SilverPalaceLauncherGlobal/Silver Palace.lnk\" \"$@\"\n"
        let line = "'env' 'CX_BOTTLE_PATH=/tmp' wine helper.exe 'watch'" + PatchStore.closeMarker
        try ("#!/bin/sh\n" + line + "\n" + command).write(to: shortcut, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: shortcut.path)
        let change = try PatchStore.legacyShortcutChange(arm)
        assert(change?.updated == "#!/bin/sh\n" + command)
        let windowsShortcut = folder.appendingPathComponent(PatchStore.windowsLink)
        try fm.createDirectory(at: windowsShortcut.deletingLastPathComponent(), withIntermediateDirectories: true)
        let originalLink = Data("original".utf8)
        let helper = Data("helper".utf8)
        let generated = Data("generated".utf8)
        let linkCache = folder.appendingPathComponent(PatchStore.helperFolder)
            .appendingPathComponent(PatchStore.digest(originalLink + helper))
        try fm.createDirectory(at: linkCache, withIntermediateDirectories: true)
        try originalLink.write(to: linkCache.appendingPathComponent("Original.lnk"))
        try helper.write(to: linkCache.appendingPathComponent("PreviewOptions.exe"))
        try generated.write(to: linkCache.appendingPathComponent("AutoClose.lnk"))
        try originalLink.write(to: windowsShortcut)
        let unmanaged = try PatchStore.linkChange(arm, enable: false)
        assert(unmanaged == nil)
        try generated.write(to: windowsShortcut)
        let restore = try PatchStore.linkChange(arm, enable: false)
        assert(restore?.updated == originalLink)
        try Data().write(to: linkCache.appendingPathComponent("Original.lnk"))
        do {
            _ = try PatchStore.linkChange(arm, enable: false)
            assertionFailure("Expected a damaged shortcut backup to be rejected")
        } catch is PatchError {}
        try originalLink.write(to: linkCache.appendingPathComponent("Original.lnk"))
        let cef = #""DETECTIVEWINE_DISABLE_CEF" = "1""#
        let close = #""DETECTIVEWINE_AUTO_CLOSE_LAUNCHER" = "1""#
        let registryMarker = #""DetectiveWine_CEF"=dword:00000001"#
        let userRegistry = folder.appendingPathComponent("user.reg")
        try registryMarker.write(to: userRegistry, atomically: true, encoding: .utf8)
        let stripped = armConfig + cef + "\r\n" + extra.replacingOccurrences(of: "\n", with: "\r\n") + close + "\r\n"
        try stripped.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        assert(PatchStore.options(in: arm) == PatchOptions(disableBrowser: true, autoCloseLauncher: true))
        try PatchStore.remove(from: arm)
        let restored = try String(contentsOf: bottle.configuration, encoding: .utf8)
        let restoredShortcut = try String(contentsOf: shortcut, encoding: .utf8)
        let browserLog = try String(contentsOf: folder.appendingPathComponent("browser.log"), encoding: .utf8)
        assert(restored == armConfig + extra.replacingOccurrences(of: "\n", with: "\r\n"))
        let restoredLink = try Data(contentsOf: windowsShortcut)
        assert(restoredLink == originalLink)
        assert(restoredShortcut == "#!/bin/sh\n" + command)
        assert(browserLog.hasSuffix("restore-browser\nrestore-browser\n"))
        try (armConfig + cef + "\r\n").write(to: bottle.configuration, atomically: true, encoding: .utf8)
        try PatchStore.install([], in: arm, options: browser, build: "27.0.0.41428")
        let reapplied = try String(contentsOf: bottle.configuration, encoding: .utf8)
        assert(reapplied.components(separatedBy: cef).count == 2 && reapplied.contains("; DetectiveWine options"))
        try fm.removeItem(at: userRegistry)
        let manual = armConfig + cef + "\r\n"
        try manual.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        try PatchStore.remove(from: arm)
        let unchanged = try String(contentsOf: bottle.configuration, encoding: .utf8)
        assert(unchanged == manual)
        assert(options.standalone == PatchOptions(metalHUD: true, disableBrowser: true, autoCloseLauncher: true))
        try fm.removeItem(at: previewWine)
        try fm.copyItem(at: wine, to: previewWine)
        try original.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        let intel = Bottle(folder: folder)
        intel.crossover = preview
        assert(!intel.isARM64 && intel.settingsOnly)
        try PatchStore.install([], in: intel, options: gpu, build: "27.0.0.41428")
        assert(PatchStore.managedConfiguration(in: intel) == nil && PatchStore.options(in: intel) == gpu)
        try PatchStore.remove(from: intel)
        bottle.crossover = gptk

        for custom in [Data("{}".utf8), profile + Data([10])] {
            try custom.write(to: bottle.gpuInfo)
            do {
                try PatchStore.setRuntimeConfiguration(runtime, in: bottle, options: gpu)
                assertionFailure("Expected gpuinfo conflict")
            } catch is PatchError {}
            assert(PatchStore.options(in: bottle) == PatchOptions())
            try PatchStore.remove(from: bottle)
            let preserved = try Data(contentsOf: bottle.gpuInfo)
            assert(preserved == custom)
        }
        try FileManager.default.removeItem(at: bottle.gpuInfo)
        try FileManager.default.createSymbolicLink(at: bottle.gpuInfo, withDestinationURL: registry)
        try PatchStore.remove(from: bottle)
        assert(FileManager.default.fileExists(atPath: bottle.gpuInfo.path))
    }
}
