namespace SuperExp.Core;

/// <summary>Gioco di un launcher che si avvia con un indirizzo. Cartella e indirizzo restano sul PC e non vanno mai inviati al ricevitore.</summary>
public record LauncherGame(string Id, string Title, string InstallPath, string LaunchUri);
