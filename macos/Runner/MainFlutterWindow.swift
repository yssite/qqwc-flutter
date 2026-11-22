import Cocoa
import FlutterMacOS
import Network

class MainFlutterWindow: NSWindow {
  private let pathMonitor = NWPathMonitor()
  private let monitorQueue = DispatchQueue(label: "com.globalspeed.macos.netlink")
  private var currentPath: NWPath?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    self.title = "Flutter 网测"
    self.appearance = NSAppearance(named: .darkAqua)
    self.backgroundColor = NSColor(red: 0x0A / 255.0, green: 0x0C / 255.0, blue: 0x11 / 255.0, alpha: 1.0)
    self.minSize = NSSize(width: 720, height: 540)
    self.setContentSize(NSSize(width: 1180, height: 760))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    registerCustomChannels(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }

  private func registerCustomChannels(messenger: FlutterBinaryMessenger) {
    let netlink = FlutterMethodChannel(name: "globalspeed/netlink", binaryMessenger: messenger)
    pathMonitor.pathUpdateHandler = { [weak self] path in
      self?.currentPath = path
      DispatchQueue.main.async {
        netlink.invokeMethod("linkChanged", arguments: "path-update")
      }
    }
    pathMonitor.start(queue: monitorQueue)

    netlink.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "snapshot":
        let path = self?.currentPath ?? self?.pathMonitor.currentPath
        var type = "none"
        if path?.status == .satisfied {
          if path?.usesInterfaceType(.wiredEthernet) == true {
            type = "ethernet"
          } else if path?.usesInterfaceType(.wifi) == true {
            type = "wifi"
          } else {
            type = "other"
          }
        }
        result(["type": type, "vpn": false, "metered": false])
      case "version":
        let info = Bundle.main.infoDictionary
        let name = (info?["CFBundleShortVersionString"] as? String) ?? ""
        let code = Int((info?["CFBundleVersion"] as? String) ?? "0") ?? 0
        result(["name": name, "code": code])
      case "permissions", "request":
        result(["location": false, "phone": false])
      case "debug":
        result(["platform": "macos"])
      default:
        result(nil)
      }
    }

    let updater = FlutterMethodChannel(name: "globalspeed/updater", binaryMessenger: messenger)
    updater.setMethodCallHandler { call, result in
      switch call.method {
      case "abis":
        result(["macos"])
      case "info":
        result(["installAllowed": false])
      case "openUrl":
        if let args = call.arguments as? [String: Any],
           let raw = args["url"] as? String,
           let url = URL(string: raw) {
          result(NSWorkspace.shared.open(url))
        } else {
          result(false)
        }
      default:
        result(false)
      }
    }
  }
}
