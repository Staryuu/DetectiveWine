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
