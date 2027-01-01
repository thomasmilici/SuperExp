using SuperExp.Core.Sessions;
using SuperExp.Core.Steam;

namespace SuperExp.Core;

/// <summary>Gioco di un launcher. Cartella e comandi restano sul PC e non vanno mai inviati al ricevitore.</summary>
/// <param name="Open">Indirizzo del launcher, oppure programma da aprire.</param>
/// <param name="Client">Programma del launcher che deve essere già aperto, altrimenti il comando va perso.</param>
/// <param name="Artwork">Immagini già presenti nell'installazione, usate se il negozio non ne offre di migliori.</param>
/// <param name="RuntimeProgram">Eventuale runner fuori dalla cartella del gioco che costituisce il processo da sorvegliare.</param>
public record LauncherGame(string Id, string Title, string InstallPath, string Open, string Arguments = "", string? Client = null, GameArtwork? Artwork = null, string? RuntimeProgram = null)
{
    public bool Owns(string? program) => PathRules.IsInside(program, InstallPath)
        || RuntimeProgram is not null && string.Equals(program, RuntimeProgram, StringComparison.OrdinalIgnoreCase);
}
