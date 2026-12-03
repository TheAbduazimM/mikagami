#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cwctype>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

namespace {

bool IsSupportedImagePath(const std::wstring& path) {
  const auto dot = path.find_last_of(L'.');
  if (dot == std::wstring::npos) {
    return false;
  }
  std::wstring ext = path.substr(dot);
  std::transform(ext.begin(), ext.end(), ext.begin(),
                 [](wchar_t c) { return static_cast<wchar_t>(std::towlower(c)); });
  return ext == L".png" || ext == L".jpg" || ext == L".jpeg" ||
         ext == L".webp" || ext == L".gif" || ext == L".bmp";
}

std::vector<uint8_t> EncodeHBitmapToPng(HBITMAP hbitmap) {
  std::vector<uint8_t> output;
  if (hbitmap == nullptr) {
    return output;
  }

  Microsoft::WRL::ComPtr<IWICImagingFactory> factory;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                              CLSCTX_INPROC_SERVER,
                              IID_PPV_ARGS(&factory)))) {
    return output;
  }

  Microsoft::WRL::ComPtr<IWICBitmap> wic_bitmap;
  if (FAILED(factory->CreateBitmapFromHBITMAP(
          hbitmap, nullptr, WICBitmapUseAlpha, &wic_bitmap))) {
    return output;
  }

  Microsoft::WRL::ComPtr<IStream> memory_stream;
  if (FAILED(CreateStreamOnHGlobal(nullptr, TRUE, &memory_stream))) {
    return output;
  }

  Microsoft::WRL::ComPtr<IWICBitmapEncoder> encoder;
  if (FAILED(factory->CreateEncoder(GUID_ContainerFormatPng, nullptr,
                                    &encoder))) {
    return output;
  }

  if (FAILED(encoder->Initialize(memory_stream.Get(),
                                 WICBitmapEncoderNoCache))) {
    return output;
  }

  Microsoft::WRL::ComPtr<IWICBitmapFrameEncode> frame;
  Microsoft::WRL::ComPtr<IPropertyBag2> props;
  if (FAILED(encoder->CreateNewFrame(&frame, &props))) {
    return output;
  }

  if (FAILED(frame->Initialize(props.Get()))) {
    return output;
  }

  if (FAILED(frame->WriteSource(wic_bitmap.Get(), nullptr))) {
    return output;
  }

  if (FAILED(frame->Commit()) || FAILED(encoder->Commit())) {
    return output;
  }

  STATSTG stat{};
  if (FAILED(memory_stream->Stat(&stat, STATFLAG_NONAME)) ||
      stat.cbSize.QuadPart == 0) {
    return output;
  }

  LARGE_INTEGER zero{};
  if (FAILED(memory_stream->Seek(zero, STREAM_SEEK_SET, nullptr))) {
    return output;
  }

  const size_t total_size = static_cast<size_t>(stat.cbSize.QuadPart);
  output.resize(total_size);
  ULONG bytes_read = 0;
  if (FAILED(memory_stream->Read(output.data(),
                                 static_cast<ULONG>(total_size),
                                 &bytes_read))) {
    output.clear();
    return output;
  }
  output.resize(bytes_read);
  return output;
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
  SetupWindowChannel();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Включаем нативный Drag-and-Drop файлов на окно Windows
  DragAcceptFiles(GetHandle(), TRUE);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::SetupWindowChannel() {
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "mikagami/window",
          &flutter::StandardMethodCodec::GetInstance());

  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setFullScreen") {
          const auto* enabled = std::get_if<bool>(call.arguments());
          if (enabled != nullptr) {
            SetFullScreen(*enabled);
            result->Success(flutter::EncodableValue(is_fullscreen_));
          } else {
            result->Error("INVALID_ARGS", "Expected bool argument");
          }
          return;
        }
        if (call.method_name() == "isFullScreen") {
          result->Success(flutter::EncodableValue(is_fullscreen_));
          return;
        }
        if (call.method_name() == "getClipboardImage") {
          result->Success(ReadClipboardImage());
          return;
        }
        result->NotImplemented();
      });
}

void FlutterWindow::SetFullScreen(bool enabled) {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr || is_fullscreen_ == enabled) {
    return;
  }

  if (enabled) {
    saved_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
    saved_placement_.length = sizeof(WINDOWPLACEMENT);
    GetWindowPlacement(hwnd, &saved_placement_);

    MONITORINFO mi = {sizeof(MONITORINFO)};
    if (GetMonitorInfo(MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY),
                       &mi)) {
      SetWindowLongPtr(
          hwnd, GWL_STYLE,
          saved_style_ & ~static_cast<LONG_PTR>(WS_OVERLAPPEDWINDOW));
      SetWindowPos(hwnd, HWND_TOP, mi.rcMonitor.left, mi.rcMonitor.top,
                   mi.rcMonitor.right - mi.rcMonitor.left,
                   mi.rcMonitor.bottom - mi.rcMonitor.top,
                   SWP_NOOWNERZORDER | SWP_FRAMECHANGED);
      is_fullscreen_ = true;
    }
  } else {
    SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_);
    SetWindowPlacement(hwnd, &saved_placement_);
    SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                     SWP_FRAMECHANGED);
    is_fullscreen_ = false;
  }
}

void FlutterWindow::HandleDropFiles(HDROP hdrop) {
  if (hdrop == nullptr) {
    return;
  }

  flutter::EncodableList dropped_paths;
  const UINT count = DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
  for (UINT i = 0; i < count; ++i) {
    const UINT length = DragQueryFileW(hdrop, i, nullptr, 0);
    if (length == 0) {
      continue;
    }
    std::wstring path(length + 1, L'\0');
    DragQueryFileW(hdrop, i, path.data(), length + 1);
    path.resize(length);
    if (IsSupportedImagePath(path)) {
      dropped_paths.emplace_back(Utf8FromUtf16(path.c_str()));
    }
  }
  DragFinish(hdrop);

  if (!dropped_paths.empty() && window_channel_) {
    window_channel_->InvokeMethod(
        "onFilesDropped",
        std::make_unique<flutter::EncodableValue>(dropped_paths));
  }
}

flutter::EncodableValue FlutterWindow::ReadClipboardImage() {
  if (!OpenClipboard(GetHandle())) {
    return flutter::EncodableValue();
  }

  flutter::EncodableValue result;

  // 1. Проверяем скопированные файлы-картинки из Проводника (CF_HDROP)
  if (IsClipboardFormatAvailable(CF_HDROP)) {
    HANDLE data = GetClipboardData(CF_HDROP);
    if (data != nullptr) {
      HDROP hdrop = static_cast<HDROP>(GlobalLock(data));
      if (hdrop != nullptr) {
        const UINT count = DragQueryFileW(hdrop, 0xFFFFFFFF, nullptr, 0);
        for (UINT i = 0; i < count; ++i) {
          const UINT length = DragQueryFileW(hdrop, i, nullptr, 0);
          if (length == 0) continue;
          std::wstring path(length + 1, L'\0');
          DragQueryFileW(hdrop, i, path.data(), length + 1);
          path.resize(length);
          if (IsSupportedImagePath(path)) {
            flutter::EncodableMap map;
            map[flutter::EncodableValue("path")] =
                flutter::EncodableValue(Utf8FromUtf16(path.c_str()));
            result = flutter::EncodableValue(map);
            break;
          }
        }
        GlobalUnlock(data);
      }
    }
  }

  // 2. Проверяем скриншоты и скопированные картинки (CF_BITMAP -> PNG через WIC)
  if (result.IsNull() && IsClipboardFormatAvailable(CF_BITMAP)) {
    HBITMAP hbitmap = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP));
    if (hbitmap != nullptr) {
      std::vector<uint8_t> png_bytes = EncodeHBitmapToPng(hbitmap);
      if (!png_bytes.empty()) {
        flutter::EncodableMap map;
        map[flutter::EncodableValue("bytes")] =
            flutter::EncodableValue(png_bytes);
        map[flutter::EncodableValue("extension")] =
            flutter::EncodableValue("png");
        result = flutter::EncodableValue(map);
      }
    }
  }

  CloseClipboard();
  return result;
}

void FlutterWindow::OnDestroy() {
  window_channel_.reset();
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
    case WM_DROPFILES:
      HandleDropFiles(reinterpret_cast<HDROP>(wparam));
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
