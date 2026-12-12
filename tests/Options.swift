import Foundation

@main
struct OptionsTest {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bottle = Bottle(folder: folder)
        let other = Bottle(folder: folder.appendingPathComponent("Other"))
        let originalSource = other.crossover
        let gptk = folder.appendingPathComponent("CrossOver GPTK.app")
        defer { UserDefaults.standard.removeObject(forKey: "crossOverPath." + folder.path) }
        bottle.crossover = gptk
        assert(Bottle(folder: folder).crossover.path == gptk.path)
        assert(other.crossover == originalSource)
        assert(PatchStore.crossoverBuild(gptk) == nil)
        let module = PatchModule(file: "test.dll", destination: "test.dll", sha256: "abc")
        let manifest = PatchManifest(id: "test", name: "Test", crossoverBuild: PatchStore.supportedBuild, modules: [module])
        let packages = [PatchPackage(manifest: manifest, folder: folder)]
        let stockRuntime = try PatchStore.runtime(for: packages, source: originalSource)
        let gptkRuntime = try PatchStore.runtime(for: packages, source: bottle.crossover)
        assert(stockRuntime != gptkRuntime)
        let metal = gptk.appendingPathComponent("Contents/SharedSupport/CrossOver/lib64/apple_gptk/external/D3DMetal.framework/D3DMetal")
        try FileManager.default.createDirectory(at: metal.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: metal)
        let updated = try PatchStore.runtime(for: packages, source: gptk)
        assert(updated != gptkRuntime)
        let runtime = PatchStore.runtimeConfiguration(gptkRuntime)
        for original in ["[Bottle]\n", "[EnvironmentVariables]\n\"WINEMSYNC\" = \"1\"\n", "[EnvironmentVariables]\r\n\"WINEMSYNC\" = \"1\"\r\n[Wine]\r\n"] {
            try original.write(to: bottle.configuration, atomically: true, encoding: .utf8)
            for enabled in [true, true, false, true] {
                try PatchStore.setRuntimeConfiguration(runtime, in: bottle, metalHUD: enabled)
                assert(PatchStore.metalHUD(in: bottle) == enabled)
                assert(PatchStore.managedConfiguration(in: bottle) == runtime)
            }
            try PatchStore.setRuntimeConfiguration("", in: bottle)
            let restored = try String(contentsOf: bottle.configuration, encoding: .utf8)
            assert(restored == original)
        }
        let custom = "[EnvironmentVariables]\n\"MTL_HUD_ENABLED\" = \"0\"\n"
        try custom.write(to: bottle.configuration, atomically: true, encoding: .utf8)
        do {
            try PatchStore.setRuntimeConfiguration(runtime, in: bottle, metalHUD: true)
            assertionFailure("Expected a conflict")
        } catch is PatchError {}
        let unchanged = try String(contentsOf: bottle.configuration, encoding: .utf8)
        assert(unchanged == custom)
    }
}
