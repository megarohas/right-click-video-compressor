// The video compression item of the Windows 11 File Explorer menu - both the short (new) and the full one:
//   folder (one or more)           -> "Compress all videos in folder and subfolders"
//   video file (one or more)       -> "Compress video" / "Compress 3 videos"
//   folders together with videos   -> "Compress videos and folders with subfolders"
// The sub-items are the same everywhere: "Downscale to 1200 px wide" and "Keep original resolution". Files only -
// convert.bat / convert_fullres.bat (the selected files, without their neighbors); any folders - *_recursive.bat
// (whole folders with subfolders; the files are taken as they are).
// The texts are in English, or in Russian with the user's environment variable VC_LANG=ru (install-menu.ps1 sets it).
//
// The new menu shows only IExplorerCommand handlers from packages with an identity, so the DLL is registered
// by a package with an external location (AppxManifest.xml, build.ps1). The DLL itself lives in shellext\package,
// the batch files two levels up - those are what it runs. The video extensions (exts.h and the file types
// in the manifest) are taken by build.ps1 from the $Exts list in convert.bat.
//
// The DLL runs not in Explorer but in dllhost.exe (SurrogateServer in the manifest), which exits soon after
// the click. Explorer still waits for the answers: no exceptions may escape, nothing slow in GetState.
// The batch file is started without the package identity: removing or updating the package does not stop a running job.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shobjidl_core.h>
#include <shlwapi.h>
#include <new>
#include <string>
#include <vector>
#include "exts.h"   // kVideoExts[] - build.ps1 generates it from the $Exts list in convert.bat

// {11b42782-37ea-413d-b76c-a919d47ef522} - the same Clsid as in AppxManifest.xml
static const CLSID CLSID_VideoConvertMenu = { 0x11b42782, 0x37ea, 0x413d, { 0xb7, 0x6c, 0xa9, 0x19, 0xd4, 0x7e, 0xf5, 0x22 } };

// The interface language: the user's environment variable VC_LANG - "ru" for Russian, anything else or nothing -
// English. Read from HKCU\Environment on every call, so a change applies at once, without restarting Explorer:
// the environment of a running dllhost may be older than the setting. (HKCU\Software would not do: for a process
// of a package it is virtualized, and keys created after the package was installed are not seen there.)
static bool Russian() {
    wchar_t lang[8] = {};
    DWORD size = sizeof(lang);
    if (RegGetValueW(HKEY_CURRENT_USER, L"Environment", L"VC_LANG", RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ | RRF_NOEXPAND,
                     nullptr, lang, &size) != ERROR_SUCCESS)
        return false;
    return _wcsicmp(lang, L"ru") == 0;
}

static const wchar_t* Tr(const wchar_t* en, const wchar_t* ru) { return Russian() ? ru : en; }

struct SubItem { const wchar_t* en; const wchar_t* ru; const wchar_t* batFiles; const wchar_t* batFolders; GUID id; };
static const SubItem kSubs[] = {
    { L"Downscale to 1200 px wide", L"Уменьшить до 1200 по ширине", L"convert.bat", L"convert_recursive.bat",
      { 0xc5b777d7, 0x69dc, 0x4e84, { 0xbb, 0xb1, 0x06, 0xe5, 0x04, 0x6a, 0xcf, 0xa9 } } },
    { L"Keep original resolution", L"В исходном разрешении", L"convert_fullres.bat", L"convert_fullres_recursive.bat",
      { 0xb618a5b2, 0x5de6, 0x4524, { 0x85, 0x02, 0x11, 0x90, 0xbb, 0x28, 0x0b, 0x1b } } },
};
static const size_t kMaxCmd = 8000;     // the cmd.exe limit is 8191 characters

static HMODULE g_module = nullptr;
static volatile LONG g_objects = 0;
static volatile LONG g_locks = 0;

// The folder with the batch files: the DLL lives in <folder>\shellext\package.
static std::wstring ToolDir() {
    wchar_t buf[2048];
    DWORD n = GetModuleFileNameW(g_module, buf, ARRAYSIZE(buf));
    if (!n || n >= ARRAYSIZE(buf)) return L"";
    std::wstring p(buf, n);
    for (int up = 0; up < 3; ++up) {   // file -> package -> shellext -> the folder with the batch files
        size_t k = p.find_last_of(L'\\');
        if (k == std::wstring::npos) return L"";
        p.resize(k);
    }
    return p;
}

static void Complain(const std::wstring& text) {
    MessageBoxW(nullptr, text.c_str(), Tr(L"Compress video", L"Сжать видео"), MB_OK | MB_ICONERROR | MB_SETFOREGROUND);
}

// .ts is both MPEG-TS and TypeScript source code: a video is recognized by the sync byte 0x47
// at the start of the first two 188-byte packets.
static bool LooksLikeMpegTs(const wchar_t* path) {
    HANDLE h = CreateFileW(path, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr,
                           OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    unsigned char b[189] = {};
    DWORD got = 0;
    BOOL ok = ReadFile(h, b, sizeof(b), &got, nullptr);
    CloseHandle(h);
    return ok && got == sizeof(b) && b[0] == 0x47 && b[188] == 0x47;
}

static bool IsVideoFile(const wchar_t* path) {
    const wchar_t* ext = PathFindExtensionW(path);
    if (!ext || !*ext) return false;
    for (const wchar_t* e : kVideoExts) {
        if (_wcsicmp(ext, e) == 0) return _wcsicmp(e, L".ts") != 0 || LooksLikeMpegTs(path);
    }
    return false;
}

// What is selected: folders on a disk, video files and everything else (if there is anything else, no item).
struct Selection {
    std::vector<std::wstring> paths;
    unsigned folders = 0, videos = 0, other = 0;

    bool Usable() const { return other == 0 && folders + videos > 0; }

    std::wstring Title() const {
        bool ru = Russian();
        if (folders && !videos) {
            if (folders == 1) return ru ? L"Сжать все видео в папке и подпапках" : L"Compress all videos in folder and subfolders";
            return ru ? L"Сжать все видео в папках и подпапках" : L"Compress all videos in folders and subfolders";
        }
        if (folders) return ru ? L"Сжать видео и папки с подпапками" : L"Compress videos and folders with subfolders";
        if (videos > 1) return (ru ? L"Сжать " : L"Compress ") + std::to_wstring(videos) + (ru ? L" видео" : L" videos");
        return ru ? L"Сжать видео" : L"Compress video";
    }
};

static Selection Classify(IShellItemArray* items) {
    Selection s;
    DWORD count = 0;
    if (!items || FAILED(items->GetCount(&count))) return s;
    for (DWORD i = 0; i < count; ++i) {
        IShellItem* item = nullptr;
        if (FAILED(items->GetItemAt(i, &item)) || !item) { ++s.other; continue; }
        SFGAOF a = 0;
        PWSTR path = nullptr;
        if (SUCCEEDED(item->GetAttributes(SFGAO_FILESYSTEM | SFGAO_FOLDER | SFGAO_STREAM, &a)) && (a & SFGAO_FILESYSTEM) &&
            SUCCEEDED(item->GetDisplayName(SIGDN_FILESYSPATH, &path)) && path) {
            if ((a & SFGAO_FOLDER) && !(a & SFGAO_STREAM)) ++s.folders;   // a zip is a "folder" too, but it is a file stream
            else if (IsVideoFile(path)) ++s.videos;
            else ++s.other;
            s.paths.emplace_back(path);
            CoTaskMemFree(path);
        } else {
            ++s.other;   // libraries, "This PC" and other virtual items
        }
        item->Release();
    }
    return s;
}

static std::string ToUtf8(const std::wstring& w) {
    int n = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), (int)w.size(), nullptr, 0, nullptr, nullptr);
    std::string s(n > 0 ? (size_t)n : 0, '\0');
    if (n > 0) WideCharToMultiByte(CP_UTF8, 0, w.c_str(), (int)w.size(), &s[0], n, nullptr, nullptr);
    return s;
}

// A list of the paths (one per line, UTF-8) in the temporary folder; the batch file deletes it after reading.
static std::wstring WriteList(const std::vector<std::wstring>& paths) {
    wchar_t tmp[MAX_PATH + 1];
    DWORD n = GetTempPathW(ARRAYSIZE(tmp), tmp);
    if (!n || n > MAX_PATH) return L"";
    std::wstring name = std::wstring(tmp) + L"video-convert-list-" + std::to_wstring(GetCurrentProcessId()) + L"-" +
                        std::to_wstring(GetTickCount64()) + L".txt";
    std::string data;
    for (const auto& p : paths) { data += ToUtf8(p); data += "\r\n"; }
    HANDLE h = CreateFileW(name.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return L"";
    DWORD written = 0;
    BOOL ok = WriteFile(h, data.data(), (DWORD)data.size(), &written, nullptr) && written == data.size();
    CloseHandle(h);
    if (!ok) { DeleteFileW(name.c_str()); return L""; }
    return name;
}

// Starts the batch file in a new console window with everything selected:
// cmd /c ""batch" "path1" "path2"" - cmd strips the outer quotes itself.
static HRESULT RunBat(IShellItemArray* items, const SubItem& sub) {
    Selection sel = Classify(items);
    if (!sel.Usable()) return E_INVALIDARG;
    std::wstring dir = ToolDir();
    std::wstring batPath = dir + L"\\" + (sel.folders ? sub.batFolders : sub.batFiles);
    if (dir.empty() || GetFileAttributesW(batPath.c_str()) == INVALID_FILE_ATTRIBUTES) {
        Complain(Tr(L"Not found: ", L"Не найден ") + batPath +
                 Tr(L"\n\nThe menu item points to the folder with the batch files. If the folder was moved, run install.cmd in its new place.",
                    L"\n\nПункт меню ссылается на папку с батниками. Если её перенесли, запустите install.cmd в новом месте."));
        return HRESULT_FROM_WIN32(ERROR_FILE_NOT_FOUND);
    }

    wchar_t comspec[MAX_PATH];
    DWORD len = GetEnvironmentVariableW(L"ComSpec", comspec, ARRAYSIZE(comspec));
    if (!len || len >= ARRAYSIZE(comspec)) wcscpy_s(comspec, L"C:\\Windows\\System32\\cmd.exe");
    std::wstring head = L"\"" + std::wstring(comspec) + L"\" /c \"\"" + batPath + L"\"";
    std::wstring cmd = head;
    for (const auto& p : sel.paths) cmd += L" \"" + p + L"\"";
    cmd += L"\"";
    std::wstring list;
    if (cmd.size() > kMaxCmd) {   // hundreds of files do not fit into a command line: the batch file gets "@list"
        list = WriteList(sel.paths);
        if (list.empty()) {
            Complain(Tr(L"Cannot write the list of the selected items to the temporary folder.",
                        L"Не записать список выбранного во временную папку."));
            return E_FAIL;
        }
        cmd = head + L" \"@" + list + L"\"\"";
    }

    std::vector<wchar_t> line(cmd.begin(), cmd.end());
    line.push_back(L'\0');
    STARTUPINFOW si = {};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi = {};
    // The handler runs in a separate process (dllhost): the right to come to the foreground that Explorer gave it
    // is passed on to the console window, otherwise the window may open behind others.
    AllowSetForegroundWindow(ASFW_ANY);
    // The batch file speaks the language of the menu, even if dllhost started before the setting changed.
    SetEnvironmentVariableW(L"VC_LANG", Russian() ? L"ru" : L"en");
    if (!CreateProcessW(nullptr, line.data(), nullptr, nullptr, FALSE, CREATE_NEW_CONSOLE, nullptr, dir.c_str(), &si, &pi)) {
        DWORD e = GetLastError();
        if (!list.empty()) DeleteFileW(list.c_str());
        Complain(Tr(L"Cannot start ", L"Не запустить ") + batPath + Tr(L"\nError code ", L"\nКод ошибки ") + std::to_wstring(e));
        return HRESULT_FROM_WIN32(e);
    }
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    return S_OK;
}

// index < 0 - the root item with the submenu, otherwise the sub-item kSubs[index].
class Command final : public IExplorerCommand {
public:
    explicit Command(int index) : m_ref(1), m_index(index) { InterlockedIncrement(&g_objects); }

    IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (riid == IID_IUnknown || riid == __uuidof(IExplorerCommand)) {
            *ppv = static_cast<IExplorerCommand*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return (ULONG)InterlockedIncrement(&m_ref); }
    IFACEMETHODIMP_(ULONG) Release() override {
        LONG r = InterlockedDecrement(&m_ref);
        if (r == 0) delete this;
        return (ULONG)r;
    }

    // The root item's title depends on the selection: folders, videos or both.
    IFACEMETHODIMP GetTitle(IShellItemArray* items, LPWSTR* name) override {
        if (!name) return E_POINTER;
        *name = nullptr;
        if (m_index >= 0) return SHStrDupW(Tr(kSubs[m_index].en, kSubs[m_index].ru), name);
        try {
            return SHStrDupW(Classify(items).Title().c_str(), name);
        } catch (...) {
            return E_OUTOFMEMORY;
        }
    }
    IFACEMETHODIMP GetIcon(IShellItemArray*, LPWSTR* icon) override {
        if (!icon) return E_POINTER;
        *icon = nullptr;
        if (m_index >= 0) return E_NOTIMPL;
        wchar_t path[MAX_PATH];   // the icon of the "Videos" folder
        DWORD n = ExpandEnvironmentStringsW(L"%SystemRoot%\\System32\\imageres.dll,-189", path, ARRAYSIZE(path));
        if (!n || n > ARRAYSIZE(path)) return E_FAIL;
        return SHStrDupW(path, icon);
    }
    IFACEMETHODIMP GetToolTip(IShellItemArray*, LPWSTR* tip) override {
        if (tip) *tip = nullptr;
        return E_NOTIMPL;
    }
    IFACEMETHODIMP GetCanonicalName(GUID* id) override {
        if (!id) return E_POINTER;
        *id = m_index < 0 ? CLSID_VideoConvertMenu : kSubs[m_index].id;
        return S_OK;
    }
    // The item is shown only when folders on a disk and/or video files are selected - and nothing else.
    IFACEMETHODIMP GetState(IShellItemArray* items, BOOL, EXPCMDSTATE* state) override {
        if (!state) return E_POINTER;
        *state = ECS_ENABLED;
        if (m_index < 0 && items) {
            try {
                if (!Classify(items).Usable()) *state = ECS_HIDDEN;
            } catch (...) {
                *state = ECS_HIDDEN;
            }
        }
        return S_OK;
    }
    IFACEMETHODIMP Invoke(IShellItemArray* items, IBindCtx*) override {
        if (m_index < 0) return E_NOTIMPL;
        try {
            return RunBat(items, kSubs[m_index]);
        } catch (...) {
            return E_OUTOFMEMORY;
        }
    }
    IFACEMETHODIMP GetFlags(EXPCMDFLAGS* flags) override {
        if (!flags) return E_POINTER;
        *flags = m_index < 0 ? ECF_HASSUBCOMMANDS : ECF_DEFAULT;
        return S_OK;
    }
    IFACEMETHODIMP EnumSubCommands(IEnumExplorerCommand** out) override;

private:
    ~Command() { InterlockedDecrement(&g_objects); }
    volatile LONG m_ref;
    int m_index;
};

class SubEnum final : public IEnumExplorerCommand {
public:
    SubEnum() : m_ref(1), m_pos(0) { InterlockedIncrement(&g_objects); }

    IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (riid == IID_IUnknown || riid == __uuidof(IEnumExplorerCommand)) {
            *ppv = static_cast<IEnumExplorerCommand*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return (ULONG)InterlockedIncrement(&m_ref); }
    IFACEMETHODIMP_(ULONG) Release() override {
        LONG r = InterlockedDecrement(&m_ref);
        if (r == 0) delete this;
        return (ULONG)r;
    }

    IFACEMETHODIMP Next(ULONG celt, IExplorerCommand** out, ULONG* fetched) override {
        if (!out) return E_POINTER;
        ULONG n = 0;
        while (n < celt && m_pos < ARRAYSIZE(kSubs)) {
            Command* c = new (std::nothrow) Command((int)m_pos);
            if (!c) break;
            out[n++] = c;
            ++m_pos;
        }
        if (fetched) *fetched = n;
        return n == celt ? S_OK : S_FALSE;
    }
    IFACEMETHODIMP Skip(ULONG celt) override {
        ULONG left = (ULONG)ARRAYSIZE(kSubs) - m_pos;
        ULONG k = celt < left ? celt : left;
        m_pos += k;
        return k == celt ? S_OK : S_FALSE;
    }
    IFACEMETHODIMP Reset() override { m_pos = 0; return S_OK; }
    IFACEMETHODIMP Clone(IEnumExplorerCommand** out) override {
        if (!out) return E_POINTER;
        SubEnum* e = new (std::nothrow) SubEnum();
        if (!e) { *out = nullptr; return E_OUTOFMEMORY; }
        e->m_pos = m_pos;
        *out = e;
        return S_OK;
    }

private:
    ~SubEnum() { InterlockedDecrement(&g_objects); }
    volatile LONG m_ref;
    ULONG m_pos;
};

IFACEMETHODIMP Command::EnumSubCommands(IEnumExplorerCommand** out) {
    if (!out) return E_POINTER;
    *out = nullptr;
    if (m_index >= 0) return E_NOTIMPL;
    SubEnum* e = new (std::nothrow) SubEnum();
    if (!e) return E_OUTOFMEMORY;
    *out = e;
    return S_OK;
}

class Factory final : public IClassFactory {
public:
    IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        if (riid == IID_IUnknown || riid == IID_IClassFactory) {
            *ppv = static_cast<IClassFactory*>(this);
            AddRef();
            return S_OK;
        }
        *ppv = nullptr;
        return E_NOINTERFACE;
    }
    IFACEMETHODIMP_(ULONG) AddRef() override { return 2; }    // a static object
    IFACEMETHODIMP_(ULONG) Release() override { return 1; }
    IFACEMETHODIMP CreateInstance(IUnknown* outer, REFIID riid, void** ppv) override {
        if (!ppv) return E_POINTER;
        *ppv = nullptr;
        if (outer) return CLASS_E_NOAGGREGATION;
        Command* c = new (std::nothrow) Command(-1);
        if (!c) return E_OUTOFMEMORY;
        HRESULT hr = c->QueryInterface(riid, ppv);
        c->Release();
        return hr;
    }
    IFACEMETHODIMP LockServer(BOOL lock) override {
        if (lock) InterlockedIncrement(&g_locks); else InterlockedDecrement(&g_locks);
        return S_OK;
    }
};
static Factory g_factory;

STDAPI DllGetClassObject(REFCLSID clsid, REFIID riid, void** ppv) {
    if (!ppv) return E_POINTER;
    *ppv = nullptr;
    if (clsid != CLSID_VideoConvertMenu) return CLASS_E_CLASSNOTAVAILABLE;
    return g_factory.QueryInterface(riid, ppv);
}

STDAPI DllCanUnloadNow() {
    return (g_objects == 0 && g_locks == 0) ? S_OK : S_FALSE;
}

BOOL APIENTRY DllMain(HMODULE module, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        g_module = module;
        DisableThreadLibraryCalls(module);
    }
    return TRUE;
}
