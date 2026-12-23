// miniblink49 minimal demo
// Loads miniblink_4975_x64.dll dynamically through mb.h's function-pointer mode
// (do NOT define ENABLE_MBVIP, otherwise mb.h declares dllexport prototypes).
//
// Usage:  demo.exe [url] [/autoclose]
//         default url = demo.html located next to demo.exe

#include <windows.h>
#include <stdio.h>
#include <string>

#include "mb.h"

static mbWebView g_webView = 0;
static HWND      g_hWnd = NULL;

static std::wstring Utf8ToWide(const char* s)
{
    if (!s) return std::wstring();
    int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
    std::wstring out(n > 0 ? n - 1 : 0, L'\0');
    if (n > 0) MultiByteToWideChar(CP_UTF8, 0, s, -1, &out[0], n);
    return out;
}

static std::string WideToUtf8(const std::wstring& s)
{
    if (s.empty()) return std::string();
    int n = WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), NULL, 0, NULL, NULL);
    std::string out(n > 0 ? n : 0, '\0');
    if (n > 0) WideCharToMultiByte(CP_UTF8, 0, s.c_str(), (int)s.size(), &out[0], n, NULL, NULL);
    return out;
}

// Painted on the blink thread; blit straight into the host window.
static void MB_CALL_TYPE OnPaintUpdated(mbWebView webView, void* param, const HDC hdc,
                                        int x, int y, int cx, int cy)
{
    HWND hWnd = (HWND)param;
    if (!hWnd || !hdc) return;
    HDC hdcWindow = GetDC(hWnd);
    if (hdcWindow) {
        BitBlt(hdcWindow, x, y, cx, cy, hdc, x, y, SRCCOPY);
        ReleaseDC(hWnd, hdcWindow);
    }
}

static void MB_CALL_TYPE OnTitleChanged(mbWebView webView, void* param, const utf8* title)
{
    printf("[title] %s\n", title ? title : "(null)");
    fflush(stdout);
    if (g_hWnd) {
        std::wstring w = Utf8ToWide(title);
        if (!w.empty()) SetWindowTextW(g_hWnd, w.c_str());
    }
}

static void MB_CALL_TYPE OnUrlChanged(mbWebView webView, void* param, const utf8* url,
                                      BOOL canGoBack, BOOL canGoForward)
{
    printf("[url]   %s  (back=%d fwd=%d)\n", url ? url : "(null)",
           (int)canGoBack, (int)canGoForward);
    fflush(stdout);
}

static void MB_CALL_TYPE OnDocumentReady(mbWebView webView, void* param, mbWebFrameHandle frameId)
{
    // Runs on the blink thread. Keep it free of wke-level calls: APIs such as
    // mbGetContentWidth are gated on miniblink's internal main thread, which is
    // neither the blink thread nor the host window thread.
    printf("[ready] frame=%lld\n", (long long)frameId);
    fflush(stdout);
}

static LRESULT CALLBACK WndProc(HWND hWnd, UINT msg, WPARAM wParam, LPARAM lParam)
{
    switch (msg) {
    case WM_SIZE:
        if (g_webView && mbResize)
            mbResize(g_webView, LOWORD(lParam), HIWORD(lParam));
        return 0;
    case WM_TIMER:
        printf("[timer] autoclose triggered\n");
        fflush(stdout);
        DestroyWindow(hWnd);
        return 0;
    case WM_CLOSE:
        DestroyWindow(hWnd);
        return 0;
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hWnd, msg, wParam, lParam);
}

int main(int argc, char* argv[])
{
    bool autoclose = false;
    std::wstring startUrl;

    for (int i = 1; i < argc; ++i) {
        if (lstrcmpiA(argv[i], "/autoclose") == 0) {
            autoclose = true;
        } else if (argv[i][0]) {
            startUrl = Utf8ToWide(argv[i]);
        }
    }

    // Resolve the DLL next to the executable.
    wchar_t exePath[MAX_PATH] = { 0 };
    GetModuleFileNameW(NULL, exePath, MAX_PATH);
    std::wstring exeDir(exePath);
    size_t slash = exeDir.find_last_of(L"\\/");
    if (slash != std::wstring::npos) exeDir.resize(slash + 1);

    std::wstring dllPath = exeDir + L"miniblink_4975_x64.dll";
    if (GetFileAttributesW(dllPath.c_str()) == INVALID_FILE_ATTRIBUTES) {
        printf("FATAL: dll not found: %ls\n", dllPath.c_str());
        return 2;
    }

    if (startUrl.empty()) {
        startUrl = L"file:///" + exeDir + L"demo.html";
        for (size_t i = 0; i < startUrl.size(); ++i)
            if (startUrl[i] == L'\\') startUrl[i] = L'/';
    }

    mbSetMbDllPath(dllPath.c_str());
    mbSetMbMainDllPath(dllPath.c_str());
    mbInit(NULL);

    if (!mbCreateWebView) {
        printf("FATAL: mbInit succeeded but mbCreateWebView was not resolved\n");
        return 3;
    }
    printf("miniblink loaded: %ls\n", dllPath.c_str());
    fflush(stdout);

    WNDCLASSEXW wc = { 0 };
    wc.cbSize        = sizeof(wc);
    wc.lpfnWndProc   = WndProc;
    wc.hInstance     = GetModuleHandleW(NULL);
    wc.hCursor       = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
    wc.lpszClassName = L"mbDemoWnd";
    RegisterClassExW(&wc);

    g_hWnd = CreateWindowExW(0, L"mbDemoWnd", L"miniblink49 demo",
                             WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT,
                             1024, 768, NULL, NULL, wc.hInstance, NULL);
    if (!g_hWnd) {
        printf("FATAL: CreateWindow failed, err=%lu\n", GetLastError());
        return 4;
    }

    RECT rc = { 0 };
    GetClientRect(g_hWnd, &rc);

    g_webView = mbCreateWebView();
    if (!g_webView) {
        printf("FATAL: mbCreateWebView returned 0\n");
        return 5;
    }

    mbSetHandle(g_webView, g_hWnd);
    mbOnPaintUpdated(g_webView, OnPaintUpdated, g_hWnd);
    mbOnTitleChanged(g_webView, OnTitleChanged, NULL);
    mbOnURLChanged(g_webView, OnUrlChanged, NULL);
    mbOnDocumentReady(g_webView, OnDocumentReady, NULL);
    mbResize(g_webView, rc.right - rc.left, rc.bottom - rc.top);

    std::string urlUtf8 = WideToUtf8(startUrl);
    printf("[load]  %s\n", urlUtf8.c_str());
    fflush(stdout);
    mbLoadURL(g_webView, urlUtf8.c_str());

    ShowWindow(g_hWnd, SW_SHOWNORMAL);
    UpdateWindow(g_hWnd);

    if (autoclose) SetTimer(g_hWnd, 1, 8000, NULL);

    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    printf("[exit] destroying webview\n");
    fflush(stdout);
    if (mbDestroyWebView) mbDestroyWebView(g_webView);
    return 0;
}
