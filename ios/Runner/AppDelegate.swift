import CoreLocation
import CoreTelephony
import Flutter
import Network
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var netLinkBridge: IOSNetLinkBridge?
  private var updaterChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let bridge = IOSNetLinkBridge(messenger: messenger)
    self.netLinkBridge = bridge

    let updater = FlutterMethodChannel(name: "globalspeed/updater", binaryMessenger: messenger)
    updater.setMethodCallHandler { call, result in
      switch call.method {
      case "abis":
        result(["ios-arm64"])
      case "info":
        result(["installAllowed": false])
      case "openUrl":
        if let args = call.arguments as? [String: Any],
           let raw = args["url"] as? String,
           let url = URL(string: raw) {
          DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { ok in
              result(ok)
            }
          }
        } else {
          result(false)
        }
      default:
        result(false)
      }
    }
    self.updaterChannel = updater
  }
}

private final class IOSNetLinkBridge: NSObject, CLLocationManagerDelegate {
  private let channel: FlutterMethodChannel
  private let monitor = NWPathMonitor()
  private let monitorQueue = DispatchQueue(label: "com.globalspeed.netlink.monitor")
  private var currentPath: NWPath?

  private let locationManager = CLLocationManager()
  private var pendingPermResult: FlutterResult?
  private var pendingLocResult: FlutterResult?

  init(messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(name: "globalspeed/netlink", binaryMessenger: messenger)
    super.init()

    locationManager.delegate = self
    locationManager.desiredAccuracy = kCLLocationAccuracyKilometer

    monitor.pathUpdateHandler = { [weak self] path in
      guard let self = self else { return }
      self.currentPath = path
      DispatchQueue.main.async {
        self.channel.invokeMethod("linkChanged", arguments: "path-update")
      }
    }
    monitor.start(queue: monitorQueue)

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call: call, result: result)
    }
  }

  deinit {
    monitor.cancel()
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "snapshot":
      result(buildSnapshot())
    case "version":
      let info = Bundle.main.infoDictionary
      let name = (info?["CFBundleShortVersionString"] as? String) ?? ""
      let code = Int((info?["CFBundleVersion"] as? String) ?? "0") ?? 0
      result(["name": name, "code": code])
    case "permissions":
      result(["location": isLocationAuthorized(), "phone": false])
    case "request":
      if isLocationAuthorized() {
        result(["location": true, "phone": false])
      } else {
        pendingPermResult = result
        DispatchQueue.main.async {
          self.locationManager.requestWhenInUseAuthorization()
        }
      }
    case "location":
      if !isLocationAuthorized() {
        result(nil)
        return
      }
      pendingLocResult = result
      DispatchQueue.main.async {
        self.locationManager.requestLocation()
      }
    case "debug":
      result([
        "platform": "ios",
        "systemVersion": UIDevice.current.systemVersion,
        "model": UIDevice.current.model,
      ])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func isLocationAuthorized() -> Bool {
    let status = locationManager.authorizationStatus
    return status == .authorizedWhenInUse || status == .authorizedAlways
  }

  private func buildSnapshot() -> [String: Any] {
    let path = currentPath ?? monitor.currentPath
    var type = "none"
    if path.status == .satisfied {
      if path.usesInterfaceType(.wifi) {
        type = "wifi"
      } else if path.usesInterfaceType(.cellular) {
        type = "cellular"
      } else if path.usesInterfaceType(.wiredEthernet) {
        type = "ethernet"
      } else {
        type = "other"
      }
    }

    var map: [String: Any] = [
      "type": type,
      "vpn": false,
      "metered": path.isExpensive,
      "subId": -1,
      "simSlot": -1,
      "operatorName": "",
    ]

    if type == "cellular" {
      let info = CTTelephonyNetworkInfo()
      let radioMap = info.serviceCurrentRadioAccessTechnology ?? [:]
      let radio = radioMap.values.first ?? ""
      var nr = false
      var netType = 0
      if #available(iOS 14.1, *),
         radio == CTRadioAccessTechnologyNR || radio == CTRadioAccessTechnologyNRNSA {
        nr = true
        netType = 20
      } else if radio == CTRadioAccessTechnologyLTE {
        netType = 13
      } else if radio == CTRadioAccessTechnologyWCDMA ||
                radio == CTRadioAccessTechnologyHSDPA ||
                radio == CTRadioAccessTechnologyHSUPA ||
                radio == CTRadioAccessTechnologyCDMAEVDORev0 ||
                radio == CTRadioAccessTechnologyCDMAEVDORevA ||
                radio == CTRadioAccessTechnologyCDMAEVDORevB ||
                radio == CTRadioAccessTechnologyeHRPD {
        netType = 8
      } else if !radio.isEmpty {
        netType = 2
      }
      map["cell"] = [
        "networkType": netType,
        "nr": nr,
      ]
    }
    return map
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard let cb = pendingPermResult else { return }
    let status = manager.authorizationStatus
    if status == .notDetermined { return }
    pendingPermResult = nil
    cb(["location": isLocationAuthorized(), "phone": false])
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let cb = pendingLocResult else { return }
    pendingLocResult = nil
    guard let loc = locations.last else {
      cb(nil)
      return
    }
    CLGeocoder().reverseGeocodeLocation(loc) { placemarks, _ in
      let place = placemarks?.first
      cb([
        "lat": loc.coordinate.latitude,
        "lng": loc.coordinate.longitude,
        "accuracy": loc.horizontalAccuracy,
        "province": place?.administrativeArea ?? "",
        "city": place?.locality ?? place?.subAdministrativeArea ?? "",
      ])
    }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    guard let cb = pendingLocResult else { return }
    pendingLocResult = nil
    cb(nil)
  }
}
