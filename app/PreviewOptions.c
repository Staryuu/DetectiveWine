#include <windows.h>
#include <tlhelp32.h>
#include <stdio.h>

#define GAME "SilverPalaceClient-Win64-Shipping.exe"
#define LAUNCHER "SilverPalaceLauncherGlobal.exe"

// Keep a separate ownership marker so a user's libcef override survives removal.
static int browser(BOOL disable)
{
    HKEY key;
    const char *path = "Software\\Wine\\AppDefaults\\" GAME "\\DllOverrides";
    const char *marker = "DetectiveWine_CEF";
    DWORD type, size, owned = 0, bytes = sizeof(owned);
    LONG status = RegOpenKeyExA(HKEY_CURRENT_USER, path, 0, KEY_QUERY_VALUE | KEY_SET_VALUE, &key);
    if (status == ERROR_FILE_NOT_FOUND) {
        if (!disable) return 0;
        status = RegCreateKeyExA(HKEY_CURRENT_USER, path, 0, NULL, 0, KEY_QUERY_VALUE | KEY_SET_VALUE, NULL, &key, NULL);
    }
    if (status) return 1;
    LONG mark = RegQueryValueExA(key, marker, NULL, &type, (BYTE *)&owned, &bytes);
    BOOL ours = !mark && type == REG_DWORD && bytes == sizeof(owned) && owned == 1;
    status = RegQueryValueExA(key, "libcef", NULL, &type, NULL, &size);
    if (mark != ERROR_FILE_NOT_FOUND && !ours) return 1;
    if (!disable && !ours) return 0;
    if (status != ERROR_FILE_NOT_FOUND && (status || !ours || type != REG_SZ || size != 1)) {
        if (disable) {
            fprintf(stderr, "Silver Palace already has a custom libcef override.");
            return 1;
        }
        return RegDeleteValueA(key, marker) != ERROR_SUCCESS;
    }
    if (!disable) {
        if (!status && RegDeleteValueA(key, "libcef")) return 1;
        return RegDeleteValueA(key, marker) != ERROR_SUCCESS;
    }
    if (!status) return 0;
    owned = 1;
    if (RegSetValueExA(key, marker, 0, REG_DWORD, (BYTE *)&owned, sizeof(owned))) return 1;
    if (!RegSetValueExA(key, "libcef", 0, REG_SZ, (BYTE *)"", 1)) return 0;
    RegDeleteValueA(key, marker);
    return 1;
}

static BOOL CALLBACK close_window(HWND window, LPARAM launcher)
{
    DWORD pid;
    if (GetWindowThreadProcessId(window, &pid) && pid == (DWORD)launcher)
        PostMessageW(window, WM_CLOSE, 0, 0);
    return TRUE;
}

static BOOL find_process(HANDLE snapshot, DWORD pid, PROCESSENTRY32 *entry)
{
    if (Process32First(snapshot, entry)) do {
        if (entry->th32ProcessID == pid) return TRUE;
    } while (Process32Next(snapshot, entry));
    return FALSE;
}

static void watch(void)
{
    DWORD start = GetTickCount();
    for (;;) {
        HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
        if (snapshot == INVALID_HANDLE_VALUE) return;
        PROCESSENTRY32 entry = {.dwSize = sizeof(entry)};
        BOOL running = FALSE;
        DWORD game = 0, parent = 0;
        if (Process32First(snapshot, &entry)) do {
            if (!_stricmp(entry.szExeFile, LAUNCHER)) running = TRUE;
            if (!_stricmp(entry.szExeFile, GAME)) {
                game = entry.th32ProcessID;
                parent = entry.th32ParentProcessID;
            }
        } while (Process32Next(snapshot, &entry));
        if (game) {
            BOOL found = find_process(snapshot, parent, &entry);
            if (found && !_stricmp(entry.szExeFile, "SilverPalaceClient.exe"))
                found = find_process(snapshot, entry.th32ParentProcessID, &entry);
            CloseHandle(snapshot);
            if (!found || _stricmp(entry.szExeFile, LAUNCHER)) return;
            DWORD pid = entry.th32ProcessID;
            DWORD access = SYNCHRONIZE | PROCESS_QUERY_LIMITED_INFORMATION;
            HANDLE handles[] = {OpenProcess(access, FALSE, game), OpenProcess(access, FALSE, pid)};
            FILETIME gameStart, launcherStart, exitTime, kernel, user;
            if (handles[0] && handles[1] &&
                GetProcessTimes(handles[0], &gameStart, &exitTime, &kernel, &user) &&
                GetProcessTimes(handles[1], &launcherStart, &exitTime, &kernel, &user) &&
                CompareFileTime(&launcherStart, &gameStart) <= 0 &&
                WaitForMultipleObjects(2, handles, FALSE, 30000) == WAIT_TIMEOUT)
                EnumWindows(close_window, pid);
            for (int i = 0; i < 2; ++i) if (handles[i]) CloseHandle(handles[i]);
            return;
        }
        CloseHandle(snapshot);
        if (!running && GetTickCount() - start > 60000) return;
        Sleep(1000);
    }
}

int main(int argc, char **argv)
{
    if (argc != 2) return 1;
    if (!strcmp(argv[1], "disable-browser")) return browser(TRUE);
    if (!strcmp(argv[1], "restore-browser")) return browser(FALSE);
    if (strcmp(argv[1], "watch")) return 1;
    watch();
    return 0;
}
