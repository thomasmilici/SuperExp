using System.Security.Cryptography;
using System.Text.Json;

namespace SuperExp.Servizio;

/// <summary>Dispositivo abbinato. Del token si conserva solo l'impronta: chi legge il file non può usarlo.</summary>
public sealed record Device(string Id, string Name, string TokenHash);

public sealed class DeviceRegistry
{
    private readonly string _file;
    private readonly Lock _lock = new();
    private List<Device> _devices;

    public DeviceRegistry(string file)
    {
        _file = file;
        _devices = Load(file);
    }

    public IReadOnlyList<Device> All { get { lock (_lock) return [.. _devices]; } }

    /// <summary>Registra il dispositivo e restituisce il suo token, che non si potrà più rileggere.</summary>
    public string Add(string name)
    {
        var token = Convert.ToHexString(RandomNumberGenerator.GetBytes(32));
        lock (_lock) Save([.. _devices, new Device(Guid.NewGuid().ToString("N"), name, Hash(token))]);
        return token;
    }

    public void Remove(string id)
    {
        lock (_lock) Save([.. _devices.Where(d => d.Id != id)]);
    }

    public Device? Find(string? token)
    {
        if (string.IsNullOrEmpty(token)) return null;
        var hash = Hash(token);
        lock (_lock) return _devices.FirstOrDefault(d => d.TokenHash == hash);
    }

    private static string Hash(string token) => Convert.ToHexString(SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(token)));

    private void Save(List<Device> devices)
    {
        var temporary = _file + ".nuovo";
        File.WriteAllText(temporary, JsonSerializer.Serialize(devices));
        File.Move(temporary, _file, true);
        _devices = devices;
    }

    private static List<Device> Load(string file)
    {
        try { return File.Exists(file) ? JsonSerializer.Deserialize<List<Device>>(File.ReadAllText(file)) ?? [] : []; }
        catch (JsonException) { return []; } // file rovinato: i dispositivi si riabbinano
    }
}
