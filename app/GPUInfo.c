#define COBJMACROS
#define INITGUID
#include <dxgi1_2.h>
#include <stdio.h>

int main(void)
{
    IDXGIFactory1 *factory;
    IDXGIAdapter1 *adapter;
    DXGI_ADAPTER_DESC1 d;
    if (FAILED(CreateDXGIFactory1(&IID_IDXGIFactory1, (void **)&factory))) return 1;
    HRESULT hr = IDXGIFactory1_EnumAdapters1(factory, 0, &adapter);
    IDXGIFactory1_Release(factory);
    if (FAILED(hr)) return 1;
    hr = IDXGIAdapter1_GetDesc1(adapter, &d);
    IDXGIAdapter1_Release(adapter);
    if (FAILED(hr) || !d.SharedSystemMemory || d.DedicatedVideoMemory < (4ULL << 30)) return 1;

    ULARGE_INTEGER luid = {.LowPart = d.AdapterLuid.LowPart, .HighPart = d.AdapterLuid.HighPart};
    printf("{\"LUID\":%llu,\"VendorId\":%u,\"DeviceId\":%u,\"SubSysId\":%u,\"Revision\":%u,"
           "\"DedicatedVideoMemory\":4294967296,\"DedicatedSystemMemory\":%llu,"
           "\"SharedSystemMemory\":%llu,\"Description\":\"",
           luid.QuadPart, d.VendorId, d.DeviceId, d.SubSysId, d.Revision,
           d.DedicatedSystemMemory, d.SharedSystemMemory);
    for (size_t i = 0; i < ARRAYSIZE(d.Description) && d.Description[i]; ++i)
        printf("\\u%04x", d.Description[i]);
    puts("\"}");
    return 0;
}
