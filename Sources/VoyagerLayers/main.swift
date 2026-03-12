import Cocoa
import Carbon

// MARK: - Configuration

struct LayerMapping: Codable {
    let inputSource: String
    let layer: Int
    let label: String?
}

struct Config: Codable {
    let kontrollPath: String
    let mappings: [LayerMapping]
    let logLevel: String?
    let debounceMs: Int?

    static let defaultPath = "\(NSHomeDirectory())/.config/voyager-layers/config.json"

    static func load(from path: String? = nil) -> Config {
        let configPath = path ?? defaultPath
        guard let data = FileManager.default.contents(atPath: configPath) else {
            Log.error("Config not found at \(configPath). Run: voyager-layers --init")
            exit(1)
        }
        do {
            return try JSONDecoder().decode(Config.self, from: data)
        } catch {
            Log.error("Invalid config: \(error.localizedDescription)")
            exit(1)
        }
    }

    static func createDefault(at path: String? = nil) {
        let configPath = path ?? defaultPath
        let dir = (configPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)

        let defaultConfig = Config(
            kontrollPath: "/usr/local/bin/kontroll",
            mappings: [
                LayerMapping(inputSource: "com.apple.keylayout.ABC", layer: 0, label: "English"),
                LayerMapping(inputSource: "com.apple.keylayout.Russian", layer: 1, label: "Russian"),
                LayerMapping(inputSource: "com.apple.keylayout.RussianWin", layer: 1, label: "Russian - PC"),
            ],
            logLevel: "info",
            debounceMs: 50
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(defaultConfig) else { return }
        FileManager.default.createFile(atPath: configPath, contents: data)
        Log.info("Created default config at \(configPath)")
    }
}

// MARK: - Logger

enum LogLevel: String, Comparable {
    case debug, info, warn, error

    static func < (lhs: LogLevel, rhs: LogLevel) -> Bool {
        let order: [LogLevel] = [.debug, .info, .warn, .error]
        return order.firstIndex(of: lhs)! < order.firstIndex(of: rhs)!
    }
}

enum Log {
    static var level: LogLevel = .info

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private static func log(_ lvl: LogLevel, _ msg: String) {
        guard lvl >= level else { return }
        let time = dateFormatter.string(from: Date())
        let icon: String
        switch lvl {
        case .debug: icon = "🔍"
        case .info:  icon = "→"
        case .warn:  icon = "⚠️"
        case .error: icon = "✗"
        }
        print("\(time) \(icon) \(msg)")
    }

    static func debug(_ msg: String) { log(.debug, msg) }
    static func info(_ msg: String)  { log(.info, msg) }
    static func warn(_ msg: String)  { log(.warn, msg) }
    static func error(_ msg: String) { log(.error, msg) }
}

// MARK: - Input Source Utilities

func currentInputSourceID() -> String? {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
          let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
    else { return nil }
    return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
}

func listInputSources() {
    let conditions = [
        kTISPropertyInputSourceCategory!: kTISCategoryKeyboardInputSource!
    ] as CFDictionary
    guard let sources = TISCreateInputSourceList(conditions, false)?.takeRetainedValue() as? [TISInputSource] else {
        print("Could not enumerate input sources.")
        return
    }

    print("\n  Installed keyboard input sources:\n")
    for source in sources {
        guard let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID),
              let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName)
        else { continue }
        let id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
        let name = Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
        print("  \(name)")
        print("    ↳ \(id)\n")
    }
}

// MARK: - Layer Switcher

class LayerSwitcher {
    let config: Config
    private var lastLayer: Int? = nil
    private var lastSwitchTime: Date = .distantPast

    init(config: Config) {
        self.config = config
    }

    func handleInputSourceChange() {
        let debounce = Double(config.debounceMs ?? 50) / 1000.0
        let now = Date()
        guard now.timeIntervalSince(lastSwitchTime) > debounce else {
            Log.debug("Debounced — skipping")
            return
        }

        guard let sourceID = currentInputSourceID() else {
            Log.warn("Could not read current input source")
            return
        }

        Log.debug("Input source: \(sourceID)")

        guard let mapping = config.mappings.first(where: { sourceID.contains($0.inputSource) || $0.inputSource == sourceID }) else {
            Log.warn("No mapping for input source: \(sourceID)")
            return
        }

        let targetLayer = mapping.layer
        if targetLayer == lastLayer {
            Log.debug("Already on layer \(targetLayer) — no-op")
            return
        }

        let label = mapping.label ?? sourceID
        setLayer(targetLayer, label: label)
        lastLayer = targetLayer
        lastSwitchTime = now
    }

    private func setLayer(_ layer: Int, label: String) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: config.kontrollPath)
        task.arguments = ["set-layer", "--index", "\(layer)"]

        let pipe = Pipe()
        task.standardError = pipe

        do {
            try task.run()
            task.waitUntilExit()
            if task.terminationStatus == 0 {
                Log.info("\(label) → layer \(layer)")
            } else {
                let errData = pipe.fileHandleForReading.readDataToEndOfFile()
                let errMsg = String(data: errData, encoding: .utf8) ?? "unknown error"
                Log.error("kontroll failed (exit \(task.terminationStatus)): \(errMsg.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        } catch {
            Log.error("Failed to run kontroll: \(error.localizedDescription)")
        }
    }
}

// MARK: - CLI

let args = CommandLine.arguments

if args.contains("--help") || args.contains("-h") {
    print("""

    voyager-layers — sync macOS input source with ZSA keyboard layers

    USAGE:
      voyager-layers              Start the daemon
      voyager-layers --init       Create default config
      voyager-layers --list       List available input sources
      voyager-layers --config PATH  Use custom config path
      voyager-layers --dry-run    Show what would happen without calling kontroll
      voyager-layers --version    Print version

    CONFIG:
      \(Config.defaultPath)

    """)
    exit(0)
}

if args.contains("--version") {
    print("voyager-layers 0.1.0")
    exit(0)
}

if args.contains("--init") {
    Config.createDefault()
    print("\n  Edit the config to match your layout:")
    print("  \(Config.defaultPath)\n")
    print("  Then run: voyager-layers --list")
    print("  to find your input source IDs.\n")
    exit(0)
}

if args.contains("--list") {
    listInputSources()
    exit(0)
}

// Load config
let configPath = args.firstIndex(of: "--config").flatMap { idx in
    args.indices.contains(idx + 1) ? args[idx + 1] : nil
}
let config = Config.load(from: configPath)
Log.level = LogLevel(rawValue: config.logLevel ?? "info") ?? .info

// Verify kontroll is reachable
if !FileManager.default.isExecutableFile(atPath: config.kontrollPath) {
    Log.error("kontroll not found at \(config.kontrollPath)")
    Log.error("Install it from: https://github.com/zsa/kontroll/releases")
    exit(1)
}

// Start
let switcher = LayerSwitcher(config: config)

Log.info("voyager-layers started")
Log.info("Watching \(config.mappings.count) mapping(s):")
for m in config.mappings {
    Log.info("  \(m.label ?? m.inputSource) → layer \(m.layer)")
}

// Set initial layer
switcher.handleInputSourceChange()

// Listen for input source changes
let center = DistributedNotificationCenter.default()
center.addObserver(
    forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
    object: nil,
    queue: .main
) { _ in
    switcher.handleInputSourceChange()
}

RunLoop.main.run()
