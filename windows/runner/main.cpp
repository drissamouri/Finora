#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <sddl.h>
#include <shlobj.h>

#include <cstdlib>
#include <filesystem>
#include <memory>
#include <string>

#include "flutter_window.h"
#include "utils.h"

#pragma comment(lib, "Advapi32.lib")

namespace {

using ScopedHandle = std::unique_ptr<void, decltype(&::CloseHandle)>;

std::wstring InstanceMutexName() {
  HANDLE token_handle = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token_handle)) {
    return {};
  }
  const ScopedHandle token(token_handle, &::CloseHandle);

  DWORD user_size = 0;
  ::GetTokenInformation(token.get(), TokenUser, nullptr, 0, &user_size);
  if (user_size == 0) {
    return {};
  }
  const auto user_buffer = std::make_unique<BYTE[]>(user_size);
  if (!::GetTokenInformation(token.get(), TokenUser, user_buffer.get(),
                             user_size, &user_size)) {
    return {};
  }

  const auto* user = reinterpret_cast<const TOKEN_USER*>(user_buffer.get());
  LPWSTR sid_buffer = nullptr;
  if (!::ConvertSidToStringSidW(user->User.Sid, &sid_buffer)) {
    return {};
  }
  const std::unique_ptr<wchar_t, decltype(&::LocalFree)> sid(sid_buffer,
                                                           &::LocalFree);
  // The Local namespace scopes the mutex to the Windows session. The SID
  // separates accounts when they run apps on the same desktop.
  return std::wstring(L"Local\\com.glassledger.app.instance.") + sid.get();
}

int ReportInstanceCheckFailure() {
  ::MessageBoxW(nullptr,
                L"Finora could not check for another running instance.",
                L"Finora", MB_OK | MB_ICONERROR);
  return EXIT_FAILURE;
}

// The previous executable metadata chose the old app support directory.
// Move the entire directory so the DPAPI state and the encrypted ledger stay
// together. A same-volume rename can be retried if an upgrade is interrupted.
bool MigrateWindowsStorage() {
  PWSTR roaming = nullptr;
  if (FAILED(::SHGetKnownFolderPath(FOLDERID_RoamingAppData, KF_FLAG_DEFAULT,
                                     nullptr, &roaming))) {
    return false;
  }
  const auto free_path = [](wchar_t* value) { ::CoTaskMemFree(value); };
  const std::unique_ptr<wchar_t, decltype(free_path)> profile(roaming, free_path);
  const std::filesystem::path root(profile.get());
  const auto legacy = root / L"GlassLedger" / L"GlassLedger";
  const auto current = root / L"Finora" / L"Finora";
  std::error_code error;
  const bool has_legacy = std::filesystem::exists(legacy, error);
  if (error) return false;
  const bool has_current = std::filesystem::exists(current, error);
  if (error) return false;
  if (has_legacy && !has_current) {
    std::filesystem::create_directories(current.parent_path(), error);
    if (error) return false;
    std::filesystem::rename(legacy, current, error);
    if (error) return false;
  } else if (has_legacy && has_current) {
    const bool current_has_ledger =
        std::filesystem::exists(current / L"finora" / L"finora.sqlite", error) ||
        (!error && std::filesystem::exists(current / L"finora" / L"ledger.sqlite", error));
    if (error || !current_has_ledger) return false;
  }
  const auto legacy_ledger = current / L"glassledger";
  const bool has_legacy_ledger = std::filesystem::exists(legacy_ledger, error);
  if (error) return false;
  if (has_legacy_ledger) {
    std::filesystem::rename(legacy_ledger, current / L"finora", error);
    if (error) return false;
  }
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const auto mutex_name = InstanceMutexName();
  if (mutex_name.empty()) {
    return ReportInstanceCheckFailure();
  }
  // Keep this handle alive for the runner's lifetime. No wait or ownership is
  // needed, since existence alone prevents a second ledger session.
  ::SetLastError(ERROR_SUCCESS);
  const auto mutex_handle =
      ::CreateMutexExW(nullptr, mutex_name.c_str(), 0, SYNCHRONIZE);
  const DWORD mutex_error = ::GetLastError();
  const ScopedHandle mutex(mutex_handle, &::CloseHandle);
  if (!mutex) {
    return ReportInstanceCheckFailure();
  }
  if (mutex_error == ERROR_ALREADY_EXISTS) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  if (!MigrateWindowsStorage()) {
    ::MessageBoxW(nullptr,
                  L"Finora could not move your existing data. Close Finora and try again.",
                  L"Finora", MB_OK | MB_ICONERROR);
    ::CoUninitialize();
    return EXIT_FAILURE;
  }

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1440, 900);
  if (!window.Create(L"Finora", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
