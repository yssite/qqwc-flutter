#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <winsock2.h>
#include <iphlpapi.h>
#include <shellapi.h>

#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int size = MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                                 static_cast<int>(utf8.size()), nullptr, 0);
  if (size <= 0) return {};
  std::wstring out(size, 0);
  MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(),
                      static_cast<int>(utf8.size()), out.data(), size);
  return out;
}

flutter::EncodableMap QueryWindowsLinkSnapshot() {
  flutter::EncodableMap out;
  bool has_wifi = false;
  bool has_eth = false;
  bool has_vpn = false;
  int wifi_speed_mbps = 0;

  ULONG buf_len = 16384;
  std::vector<BYTE> buffer(buf_len);
  auto* adapters = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buffer.data());
  ULONG ret = GetAdaptersAddresses(AF_UNSPEC,
                                   GAA_FLAG_SKIP_ANYCAST |
                                       GAA_FLAG_SKIP_MULTICAST |
                                       GAA_FLAG_SKIP_DNS_SERVER,
                                   nullptr, adapters, &buf_len);
  if (ret == ERROR_BUFFER_OVERFLOW) {
    buffer.resize(buf_len);
    adapters = reinterpret_cast<IP_ADAPTER_ADDRESSES*>(buffer.data());
    ret = GetAdaptersAddresses(AF_UNSPEC,
                               GAA_FLAG_SKIP_ANYCAST |
                                   GAA_FLAG_SKIP_MULTICAST |
                                   GAA_FLAG_SKIP_DNS_SERVER,
                               nullptr, adapters, &buf_len);
  }

  if (ret == NO_ERROR) {
    for (auto* a = adapters; a != nullptr; a = a->Next) {
      if (a->OperStatus != IfOperStatusUp) continue;
      if (a->IfType == IF_TYPE_SOFTWARE_LOOPBACK) continue;
      if (a->FirstUnicastAddress == nullptr) continue;

      std::wstring desc = a->Description ? a->Description : L"";
      std::wstring fname = a->FriendlyName ? a->FriendlyName : L"";
      bool looks_vpn = (a->IfType == IF_TYPE_TUNNEL || a->IfType == IF_TYPE_PPP) ||
                       desc.find(L"VPN") != std::wstring::npos ||
                       desc.find(L"TAP-") != std::wstring::npos ||
                       desc.find(L"Wintun") != std::wstring::npos ||
                       desc.find(L"WireGuard") != std::wstring::npos ||
                       desc.find(L"Tailscale") != std::wstring::npos ||
                       desc.find(L"ZeroTier") != std::wstring::npos ||
                       fname.find(L"VPN") != std::wstring::npos;
      bool looks_virtual = desc.find(L"Hyper-V") != std::wstring::npos ||
                           desc.find(L"VirtualBox") != std::wstring::npos ||
                           desc.find(L"VMware") != std::wstring::npos ||
                           desc.find(L"vEthernet") != std::wstring::npos;

      if (looks_vpn) {
        has_vpn = true;
      } else if (a->IfType == IF_TYPE_IEEE80211) {
        has_wifi = true;
        if (a->TransmitLinkSpeed > 0 &&
            a->TransmitLinkSpeed != static_cast<ULONG64>(-1)) {
          wifi_speed_mbps =
              static_cast<int>(a->TransmitLinkSpeed / 1000000ULL);
        }
      } else if (a->IfType == IF_TYPE_ETHERNET_CSMACD && !looks_virtual) {
        has_eth = true;
      }
    }
  }

  std::string type = "none";
  if (has_eth) {
    type = "ethernet";
  } else if (has_wifi) {
    type = "wifi";
  } else if (has_vpn) {
    type = "vpn";
  }

  out[flutter::EncodableValue("type")] = flutter::EncodableValue(type);
  out[flutter::EncodableValue("vpn")] = flutter::EncodableValue(has_vpn);
  out[flutter::EncodableValue("metered")] = flutter::EncodableValue(false);
  if (type == "wifi") {
    flutter::EncodableMap wifi;
    wifi[flutter::EncodableValue("linkSpeed")] =
        flutter::EncodableValue(wifi_speed_mbps);
    out[flutter::EncodableValue("wifi")] = flutter::EncodableValue(wifi);
  }
  return out;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterCustomChannels();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegisterCustomChannels() {
  auto* messenger = flutter_controller_->engine()->messenger();

  netlink_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "globalspeed/netlink",
          &flutter::StandardMethodCodec::GetInstance());

  netlink_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const auto& method = call.method_name();
        if (method == "snapshot") {
          result->Success(flutter::EncodableValue(QueryWindowsLinkSnapshot()));
        } else if (method == "version") {
          flutter::EncodableMap map;
          std::string ver = FLUTTER_VERSION;
          auto plus = ver.find('+');
          if (plus != std::string::npos) ver = ver.substr(0, plus);
          map[flutter::EncodableValue("name")] = flutter::EncodableValue(ver);
          map[flutter::EncodableValue("code")] =
              flutter::EncodableValue(static_cast<int>(FLUTTER_VERSION_BUILD));
          result->Success(flutter::EncodableValue(map));
        } else if (method == "permissions" || method == "request") {
          flutter::EncodableMap map;
          map[flutter::EncodableValue("location")] =
              flutter::EncodableValue(false);
          map[flutter::EncodableValue("phone")] =
              flutter::EncodableValue(false);
          result->Success(flutter::EncodableValue(map));
        } else if (method == "debug") {
          flutter::EncodableMap map;
          map[flutter::EncodableValue("platform")] =
              flutter::EncodableValue("windows");
          result->Success(flutter::EncodableValue(map));
        } else if (method == "location") {
          result->Success();
        } else {
          result->NotImplemented();
        }
      });

  updater_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          messenger, "globalspeed/updater",
          &flutter::StandardMethodCodec::GetInstance());

  updater_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        const auto& method = call.method_name();
        if (method == "abis") {
          flutter::EncodableList list;
          list.emplace_back("windows-x64");
          result->Success(flutter::EncodableValue(list));
        } else if (method == "info") {
          flutter::EncodableMap map;
          map[flutter::EncodableValue("installAllowed")] =
              flutter::EncodableValue(false);
          result->Success(flutter::EncodableValue(map));
        } else if (method == "openUrl") {
          const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments());
          bool ok = false;
          if (args) {
            auto it = args->find(flutter::EncodableValue("url"));
            if (it != args->end()) {
              if (const auto* url = std::get_if<std::string>(&it->second)) {
                std::wstring wide = Utf8ToWide(*url);
                auto h = reinterpret_cast<INT_PTR>(ShellExecuteW(
                    nullptr, L"open", wide.c_str(), nullptr, nullptr,
                    SW_SHOWNORMAL));
                ok = h > 32;
              }
            }
          }
          result->Success(flutter::EncodableValue(ok));
        } else {
          result->Success(flutter::EncodableValue(false));
        }
      });
}

void FlutterWindow::OnDestroy() {
  netlink_channel_.reset();
  updater_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
