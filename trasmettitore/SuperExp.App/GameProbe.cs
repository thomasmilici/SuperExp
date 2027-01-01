using System.Diagnostics;
using System.Runtime.InteropServices;
using SuperExp.Core.Sessions;

namespace SuperExp.App;

/// <summary>Osserva dall'esterno i processi e la finestra in primo piano, senza entrare nel gioco. Lo chiude solo se lo chiede chi gioca.</summary>
internal static partial class GameProbe
{
    private const uint QueryLimitedInformation = 0x1000;
    private const uint MonitorNearest = 2;
    private const uint Next = 2;
    private const int Restore = 9;
    private const int Maximize = 3;
    private const int Minimize = 6;
    private const int StyleIndex = -16;
    private const nint CanMaximize = 0x00010000;
    private const int Cloaked = 14;

    public static SessionSample Sample(Func<uint, bool> owns) => Look(owns).Sample;

    /// <returns>Lo stato del gioco e, se è rimasta dietro ad altro, la sua finestra.</returns>
    public static (SessionSample Sample, nint Behind) Look(Func<uint, bool> owns)
    {
        var pids = Pids(owns);
        var front = pids.Count > 0 && Belongs(GetForegroundWindow(), pids) && FillsScreen(GetForegroundWindow());
        return (new SessionSample(DateTimeOffset.UtcNow, pids.Count > 0, front), pids.Count > 0 && !front ? FindWindow(pids) : 0);
    }

    /// <summary>
    /// Come <see cref="Look"/>, ma per un launcher: molti restano accesi accanto all'orologio, quindi è aperto solo se ha una finestra.
    /// </summary>
    public static (SessionSample Sample, nint Behind) LookAtLauncher(Func<uint, bool> owns)
    {
        var pids = Pids(owns);
        var front = GetForegroundWindow();
        var mine = Belongs(front, pids) && IsReal(front);
        var behind = mine ? 0 : Windows(pids).FirstOrDefault();
        return (new SessionSample(DateTimeOffset.UtcNow, mine || behind != 0, mine), behind);
    }

    /// <summary>Il processo della finestra in primo piano.</summary>
    public static uint FrontProcess => GetWindowThreadProcessId(GetForegroundWindow(), out var pid) == 0 ? 0 : pid;

    /// <summary>Ingrandisce la finestra in primo piano, se è fatta per esserlo.</summary>
    public static void FillFront()
    {
        var window = GetForegroundWindow();
        if (!IsZoomed(window) && !FillsScreen(window) && (GetWindowLongPtrW(window, StyleIndex) & CanMaximize) != 0) ShowWindow(window, Maximize);
    }

    /// <summary>Riduce a icona le finestre, senza chiudere nulla: un download in corso continua.</summary>
    public static void PutAway(Func<uint, bool> owns)
    {
        foreach (var window in Windows(Pids(owns)))
            if (!IsIconic(window)) ShowWindow(window, Minimize);
    }

    /// <summary>Porta avanti una finestra del gioco.</summary>
    /// <returns>Falso se Windows non l'ha permesso.</returns>
    public static bool Raise(nint window)
    {
        if (IsIconic(window)) ShowWindow(window, Restore);
        // Windows concede il primo piano solo a chi ha ricevuto l'ultimo evento di input: questo è vuoto, non muove e non preme nulla.
        var nothing = new Input();
        SendInput(1, ref nothing, Marshal.SizeOf<Input>());
        SetForegroundWindow(window);
        return GetForegroundWindow() == window;
    }

    /// <summary>Chiede al gioco di chiudersi, come con la X della finestra. Se dopo <paramref name="patience"/> è ancora aperto lo termina.</summary>
    /// <returns>Falso se Windows non ha permesso di terminarlo.</returns>
    public static async Task<bool> CloseAsync(Func<uint, bool> owns, TimeSpan patience, CancellationToken cancel)
    {
        Each(owns, process => process.CloseMainWindow());
        for (var waited = TimeSpan.Zero; waited < patience; waited += TimeSpan.FromMilliseconds(500))
        {
            await Task.Delay(500, cancel);
            if (!Sample(owns).GameRunning) return true;
        }
        Each(owns, process => process.Kill());
        await Task.Delay(1000, cancel);
        return !Sample(owns).GameRunning;
    }

    private static void Each(Func<uint, bool> owns, Action<Process> act)
    {
        foreach (var process in Process.GetProcesses())
            using (process)
            {
                if (!owns((uint)process.Id)) continue;
                // Già chiuso, oppure protetto: decide il controllo finale.
                try { act(process); }
                catch (Exception e) when (e is InvalidOperationException or System.ComponentModel.Win32Exception or NotSupportedException) { }
            }
    }

    /// <summary>Nome del programma in primo piano, per il registro. Mai il titolo: può contenere dati personali.</summary>
    public static string InFront()
    {
        GetWindowThreadProcessId(GetForegroundWindow(), out var pid);
        try { using var process = Process.GetProcessById((int)pid); return process.ProcessName; }
        catch (Exception e) when (e is ArgumentException or InvalidOperationException) { return "nessuno"; }
    }

    public static bool RunsFrom(uint pid, string installPath) => PathRules.IsInside(ExecutablePath(pid), installPath);

    public static bool BelongsTo(uint pid, string packageFamily) =>
        string.Equals(PackageFamily(pid), packageFamily, StringComparison.OrdinalIgnoreCase);

    private static HashSet<uint> Pids(Func<uint, bool> owns)
    {
        var pids = new HashSet<uint>();
        foreach (var process in Process.GetProcesses())
            using (process)
                if (owns((uint)process.Id))
                    pids.Add((uint)process.Id);
        return pids;
    }

    // Dalla più vicina a chi guarda.
    private static List<nint> Windows(HashSet<uint> pids)
    {
        var found = new List<nint>();
        for (var window = pids.Count == 0 ? 0 : GetTopWindow(0); window != 0; window = GetWindow(window, Next))
            if (Belongs(window, pids) && IsReal(window)) found.Add(window);
        return found;
    }

    // I launcher tengono aperte anche finestre nascoste, minuscole o solo per gli avvisi.
    private static bool IsReal(nint window) =>
        IsWindowVisible(window) && !(DwmGetWindowAttribute(window, Cloaked, out var cloaked, sizeof(int)) == 0 && cloaked != 0)
        && (IsIconic(window) || GetWindowRect(window, out var rect) && rect.Right - rect.Left >= 300 && rect.Bottom - rect.Top >= 200);

    private static bool Belongs(nint window, HashSet<uint> pids) =>
        window != 0 && GetWindowThreadProcessId(window, out var pid) != 0 && pids.Contains(pid);

    // Le finestrelle di avvio e i launcher propri del gioco non contano come "gioco pronto".
    private static bool FillsScreen(nint window)
    {
        var info = new MonitorInfo { Size = Marshal.SizeOf<MonitorInfo>() };
        if (!GetWindowRect(window, out var rect) || !GetMonitorInfoW(MonitorFromWindow(window, MonitorNearest), ref info)) return false;
        return rect.Area >= info.Monitor.Area * 0.8;
    }

    // Un gioco a schermo intero che perde il primo piano spesso si riduce a icona.
    private static nint FindWindow(HashSet<uint> pids)
    {
        for (var window = GetTopWindow(0); window != 0; window = GetWindow(window, Next))
            if (Belongs(window, pids) && IsWindowVisible(window) && (IsIconic(window) || FillsScreen(window)))
                return window;
        return 0;
    }

    public static string? ExecutablePath(uint pid) => Query(pid, handle =>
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

    // INPUT di tipo mouse, tutto a zero: 40 byte a 64 bit.
    [StructLayout(LayoutKind.Sequential, Size = 40)]
    private struct Input;

    [LibraryImport("user32.dll")] private static partial uint SendInput(uint count, ref Input inputs, int size);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool SetForegroundWindow(nint window);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool ShowWindow(nint window, int how);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool IsIconic(nint window);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool IsWindowVisible(nint window);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool IsZoomed(nint window);
    [LibraryImport("user32.dll")] private static partial nint GetWindowLongPtrW(nint window, int index);
    [LibraryImport("dwmapi.dll")] private static partial int DwmGetWindowAttribute(nint window, int attribute, out int value, int size);
    [LibraryImport("user32.dll")] private static partial nint GetTopWindow(nint parent);
    [LibraryImport("user32.dll")] private static partial nint GetWindow(nint window, uint which);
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
