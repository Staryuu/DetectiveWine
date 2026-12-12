import Foundation

@main
struct OptionsTest {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let bottle = Bottle(folder: folder)
        let runtime = PatchStore.runtimeConfiguration(folder)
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
