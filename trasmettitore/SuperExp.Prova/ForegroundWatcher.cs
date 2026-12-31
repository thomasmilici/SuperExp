using System.Runtime.InteropServices;

namespace SuperExp.Prova;

/// <summary>Avvisa appena cambia la finestra in primo piano. Da creare e usare nel thread della finestra.</summary>
internal sealed partial class ForegroundWatcher : IDisposable
{
    private const uint ForegroundChanged = 0x0003;
    private const uint OutOfContext = 0;

    private delegate void Callback(nint hook, uint kind, nint window, int item, int child, uint thread, uint time);

    // Il riferimento va tenuto: Windows chiama questa funzione finché il controllo è attivo.
    private readonly Callback _callback;
    private readonly nint _hook;

    public ForegroundWatcher(Action changed)
    {
        _callback = (_, _, _, _, _, _, _) => changed();
        _hook = SetWinEventHook(ForegroundChanged, ForegroundChanged, 0, _callback, 0, 0, OutOfContext);
    }

    public void Dispose()
    {
        if (_hook != 0) UnhookWinEvent(_hook);
        GC.KeepAlive(_callback);
    }

    [LibraryImport("user32.dll")]
    private static partial nint SetWinEventHook(uint first, uint last, nint module, Callback callback, uint process, uint thread, uint flags);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool UnhookWinEvent(nint hook);
}
