#include "ModSDK.h"

static HANDLE s_StartupEvent = nullptr;

// Used by the DirectInput proxy to hold the game until the hooks are installed.
extern "C" __declspec(dllexport) bool __cdecl HMASDK_WaitForStartup(DWORD p_TimeoutMs)
{
    return s_StartupEvent && WaitForSingleObject(s_StartupEvent, p_TimeoutMs) == WAIT_OBJECT_0;
}

DWORD WINAPI StartupProc(LPVOID)
{
    ModSDK& sdk = ModSDK::GetInstance();

    sdk.Startup();

    if (s_StartupEvent)
    {
        SetEvent(s_StartupEvent);
    }

    while (!sdk.IsCleanupRequested())
    {
        Sleep(10);
    }

    sdk.Cleanup();

    return 0;
}

BOOL APIENTRY DllMain(HMODULE hModule, DWORD dwReason, LPVOID lpReserved)
{
    if (dwReason == DLL_PROCESS_ATTACH)
    {
        s_StartupEvent = CreateEventA(nullptr, TRUE, FALSE, nullptr);

        HANDLE handle = CreateThread(nullptr, 0, StartupProc, nullptr, 0, nullptr);

        if (handle)
        {
            CloseHandle(handle);
        }
    }

    return TRUE;
}
