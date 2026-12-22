#include "dinput.h"

#include <cstring>

static HMODULE originalDirectInput = nullptr;
static HMODULE sdk = nullptr;

using DirectInput8Create_t = HRESULT(WINAPI*)(HINSTANCE, DWORD, REFIID, LPVOID*, LPUNKNOWN);
static DirectInput8Create_t originalDirectInput8Create = nullptr;

using OpenMutexA_t = HANDLE(WINAPI*)(DWORD, BOOL, LPCSTR);
static OpenMutexA_t originalOpenMutexA = nullptr;
static ULONG_PTR* openMutexAImport = nullptr;

using WaitForStartup_t = bool(__cdecl*)(DWORD);

static INIT_ONCE sdkInitOnce = INIT_ONCE_STATIC_INIT;
static bool isLoadDeferred = false;

static constexpr DWORD c_StartupTimeoutMs = 30000;

static BOOL CALLBACK LoadDeferredSDK(PINIT_ONCE, PVOID, PVOID*)
{
    sdk = LoadLibraryA("HitmanAbsolutionSDK");

    if (!sdk)
    {
        MessageBoxA(nullptr, "Could not load HitmanAbsolutionSDK.dll. The game will start without the mod SDK.", "Mod SDK Error", MB_OK | MB_ICONERROR);

        return TRUE;
    }

    // The SDK installs its hooks from its own thread. Hold the game here until that is done so
    // it can't run past the functions the SDK needs to intercept (e.g. ZHitman5Module::Initialize).
    const auto waitForStartup = reinterpret_cast<WaitForStartup_t>(GetProcAddress(sdk, "HMASDK_WaitForStartup"));

    if (waitForStartup)
    {
        waitForStartup(c_StartupTimeoutMs);
    }

    return TRUE;
}

static void EnsureSDKLoaded()
{
    if (isLoadDeferred)
    {
        InitOnceExecuteOnce(&sdkInitOnce, LoadDeferredSDK, nullptr, nullptr);
    }
}

static bool WriteImport(ULONG_PTR* p_Import, ULONG_PTR p_Value)
{
    DWORD oldProtect;

    if (!VirtualProtect(p_Import, sizeof(*p_Import), PAGE_READWRITE, &oldProtect))
    {
        return false;
    }

    *p_Import = p_Value;

    VirtualProtect(p_Import, sizeof(*p_Import), oldProtect, &oldProtect);

    return true;
}

static HANDLE WINAPI OpenMutexADetour(DWORD p_DesiredAccess, BOOL p_InheritHandle, LPCSTR p_Name)
{
    WriteImport(openMutexAImport, reinterpret_cast<ULONG_PTR>(originalOpenMutexA));
    EnsureSDKLoaded();

    // Called last so that the caller sees the right GetLastError value.
    return originalOpenMutexA(p_DesiredAccess, p_InheritHandle, p_Name);
}

static const IMAGE_IMPORT_DESCRIPTOR* FindImportedModule(uintptr_t p_Base, const char* p_ModuleName)
{
    const auto* dosHeader = reinterpret_cast<const IMAGE_DOS_HEADER*>(p_Base);
    const auto* ntHeaders = reinterpret_cast<const IMAGE_NT_HEADERS*>(p_Base + dosHeader->e_lfanew);
    const auto& directory = ntHeaders->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];

    if (!directory.VirtualAddress)
    {
        return nullptr;
    }

    for (const auto* module = reinterpret_cast<const IMAGE_IMPORT_DESCRIPTOR*>(p_Base + directory.VirtualAddress); module->Name; ++module)
    {
        if (_stricmp(reinterpret_cast<const char*>(p_Base + module->Name), p_ModuleName) == 0)
        {
            return module;
        }
    }

    return nullptr;
}

static ULONG_PTR* FindImport(uintptr_t p_Base, const char* p_ModuleName, const char* p_FunctionName)
{
    const auto* module = FindImportedModule(p_Base, p_ModuleName);

    if (!module || !module->OriginalFirstThunk)
    {
        return nullptr;
    }

    const auto* names = reinterpret_cast<const IMAGE_THUNK_DATA*>(p_Base + module->OriginalFirstThunk);
    auto* addresses = reinterpret_cast<IMAGE_THUNK_DATA*>(p_Base + module->FirstThunk);

    for (; names->u1.AddressOfData; ++names, ++addresses)
    {
        if (IMAGE_SNAP_BY_ORDINAL(names->u1.Ordinal))
        {
            continue;
        }

        const auto* import = reinterpret_cast<const IMAGE_IMPORT_BY_NAME*>(p_Base + names->u1.AddressOfData);

        if (strcmp(reinterpret_cast<const char*>(import->Name), p_FunctionName) == 0)
        {
            return reinterpret_cast<ULONG_PTR*>(&addresses->u1.Function);
        }
    }

    return nullptr;
}

// The Steam executable hashes parts of its own code at the start of WinMain and uses the result to
// find functions to call. If the SDK has already written its hooks by then, the hash is wrong and
// the game crashes. Which one gets there first is a race, and under Wine on macOS the SDK wins it
// every time. So wait until the game opens its single instance mutex, which it does right
// after the check and before any engine code runs.
//
// Returns false if there is nothing to wait for, e.g. for the GOG executables.
static bool DeferSDKLoad()
{
    const auto base = reinterpret_cast<uintptr_t>(GetModuleHandleA(nullptr));

    if (!FindImportedModule(base, "steam_api.dll"))
    {
        return false;
    }

    openMutexAImport = FindImport(base, "KERNEL32.dll", "OpenMutexA");

    if (!openMutexAImport)
    {
        return false;
    }

    originalOpenMutexA = reinterpret_cast<OpenMutexA_t>(*openMutexAImport);
    isLoadDeferred = WriteImport(openMutexAImport, reinterpret_cast<ULONG_PTR>(&OpenMutexADetour));

    return isLoadDeferred;
}

BOOL WINAPI DllMain(HINSTANCE hinstDLL, DWORD fdwReason, LPVOID lpReserved)
{
    if (fdwReason == DLL_PROCESS_ATTACH)
    {
        char dinput8Path[MAX_PATH] = { 0 };

        GetSystemDirectoryA(dinput8Path, MAX_PATH);
        strcat_s(dinput8Path, MAX_PATH, "\\dinput8.dll");

        originalDirectInput = LoadLibraryA(dinput8Path);

        if (!originalDirectInput)
        {
            return false;
        }

        originalDirectInput8Create = reinterpret_cast<DirectInput8Create_t>(GetProcAddress(originalDirectInput, "DirectInput8Create"));

        if (!originalDirectInput8Create)
        {
            return false;
        }

        if (!DeferSDKLoad())
        {
            sdk = LoadLibraryA("HitmanAbsolutionSDK");

            if (!sdk)
            {
                return false;
            }
        }
    }
    else if (fdwReason == DLL_PROCESS_DETACH)
    {
        if (originalDirectInput)
        {
            FreeLibrary(originalDirectInput);

            originalDirectInput = nullptr;
            originalDirectInput8Create = nullptr;
        }

        if (sdk)
        {
            FreeLibrary(sdk);

            sdk = nullptr;
        }
    }

    return true;
}

HRESULT WINAPI DirectInput8Create(HINSTANCE hinst, DWORD dwVersion, REFIID riidltf, LPVOID* ppvOut, LPUNKNOWN punkOuter)
{
    // Fallback in case the game got here without opening its mutex.
    EnsureSDKLoaded();

    if (originalDirectInput8Create)
    {
        return originalDirectInput8Create(hinst, dwVersion, riidltf, ppvOut, punkOuter);
    }

    return E_FAIL;
}
