using System.Text;
using System.Text.Json;

namespace SuperExp.Core.Epic;

/// <summary>
/// Titoli, categorie e immagini che il launcher di Epic tiene sul PC. Quello di prima li scriveva in Base64 come elenco, quello nuovo in chiaro
/// per identificativo. È una copia con scadenza: una voce può mancare anche per un gioco installato.
/// </summary>
internal sealed class EpicCatalog
{
    private readonly JsonElement? _root;

    public EpicCatalog(string file)
    {
        try
        {
            var text = SharedFile.Read(file).Trim();
            using var document = JsonDocument.Parse(text.StartsWith('{') ? text : Encoding.UTF8.GetString(Convert.FromBase64String(text)));
            _root = document.RootElement.Clone();
        }
        catch (Exception e) when (e is JsonException or FormatException or IOException or UnauthorizedAccessException) { }
    }

    public JsonElement? Find(string itemId) => _root.Get("items").Get(itemId).Get("item") ?? _root.Items().FirstOrDefault(i => i.Get("id").Text() == itemId);
}
