using System.Diagnostics;
using System.Runtime.InteropServices;
using SuperExp.Core.Sessions;

namespace SuperExp.Prova;

/// <summary>Osserva dall'esterno i processi e la finestra in primo piano, senza entrare nel gioco.</summary>
internal static partial class GameProbe
{
    private const uint QueryLimitedInformation = 0x1000;
    private const uint MonitorNearest = 2;

    public static SessionSample Sample(Func<uint, bool> owns)
    {
        var pids = new HashSet<uint>();
        foreach (var process in Process.GetProcesses())
            using (process)
                if (owns((uint)process.Id))
                    pids.Add((uint)process.Id);
        return new SessionSample(DateTimeOffset.UtcNow, pids.Count > 0, pids.Count > 0 && FillsScreen(pids));
    }

    public static bool RunsFrom(uint pid, string installPath) => PathRules.IsInside(ExecutablePath(pid), installPath);

    public static bool BelongsTo(uint pid, string packageFamily) =>
        string.Equals(PackageFamily(pid), packageFamily, StringComparison.OrdinalIgnoreCase);

    // Le finestrelle di avvio e i launcher propri del gioco non contano come "gioco pronto".
    private static bool FillsScreen(HashSet<uint> pids)
    {
        var window = GetForegroundWindow();
        if (window == 0 || GetWindowThreadProcessId(window, out var pid) == 0 || !pids.Contains(pid)) return false;
        var info = new MonitorInfo { Size = Marshal.SizeOf<MonitorInfo>() };
        if (!GetWindowRect(window, out var rect) || !GetMonitorInfoW(MonitorFromWindow(window, MonitorNearest), ref info)) return false;
        return rect.Area >= info.Monitor.Area * 0.8;
    }

    private static string? ExecutablePath(uint pid) => Query(pid, handle =>
    {
        var buffer = new char[1024];
        var length = buffer.Length;
        return QueryFullProcessImageNameW(handle, 0, buffer, ref length) ? new string(buffer, 0, length) : null;
    });

    private static string? PackageFamily(uint pid) => Query(pid, handle =>
    {
        var buffer = new char[256];
        var length = (uint)buffer.Length;
        // La lunghezza comprende il terminatore. Per i processi senza pacchetto la funzione restituisce un errore.
        return GetPackageFamilyName(handle, ref length, buffer) == 0 && length > 0 ? new string(buffer, 0, (int)length - 1) : null;
    });

    private static string? Query(uint pid, Func<nint, string?> read)
    {
        var handle = OpenProcess(QueryLimitedInformation, false, pid);
        if (handle == 0) return null;
        try { return read(handle); }
        finally { CloseHandle(handle); }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Rect
    {
        public int Left, Top, Right, Bottom;
        public readonly double Area => (double)(Right - Left) * (Bottom - Top);
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MonitorInfo
    {
        public int Size;
        public Rect Monitor, Work;
        public uint Flags;
    }

    [LibraryImport("user32.dll")] private static partial nint GetForegroundWindow();
    [LibraryImport("user32.dll")] private static partial uint GetWindowThreadProcessId(nint window, out uint processId);
    [LibraryImport("user32.dll")] private static partial nint MonitorFromWindow(nint window, uint flags);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetWindowRect(nint window, out Rect rect);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetMonitorInfoW(nint monitor, ref MonitorInfo info);
    [LibraryImport("kernel32.dll")] private static partial nint OpenProcess(uint access, [MarshalAs(UnmanagedType.Bool)] bool inherit, uint processId);
    [LibraryImport("kernel32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool CloseHandle(nint handle);
    [LibraryImport("kernel32.dll", StringMarshalling = StringMarshalling.Utf16)] private static partial int GetPackageFamilyName(nint process, ref uint length, [Out] char[] name);
    [LibraryImport("kernel32.dll", StringMarshalling = StringMarshalling.Utf16)] [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool QueryFullProcessImageNameW(nint process, uint flags, [Out] char[] path, ref int length);
}
