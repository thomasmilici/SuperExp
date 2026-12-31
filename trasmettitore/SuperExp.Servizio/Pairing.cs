using System.Buffers.Binary;
using System.Globalization;
using System.Security.Cryptography;

namespace SuperExp.Servizio;

public sealed record PairingStart(string Id, byte[] Nonce);
public sealed record PairingRequest(string Id, string Name, string Code);

/// <summary>
/// Abbinamento a confronto di codici, come nel Bluetooth: TV e PC mostrano lo stesso numero e l'utente conferma sul PC.
/// Il numero dipende dal certificato visto dal ricevitore, quindi con un intermediario i due numeri sono diversi.
/// Il ricevitore si impegna sul proprio valore casuale prima di vedere quello del PC: nessuno può scegliere
/// il proprio valore per far coincidere i codici, resta solo una possibilità su un milione.
/// </summary>
public sealed class Pairing(byte[] certificateFingerprint, DeviceRegistry devices, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Validity = TimeSpan.FromMinutes(2);

    private sealed record Attempt(string Id, string Name, byte[] Commitment, byte[] Nonce, DateTimeOffset At)
    {
        public string? Code { get; set; }
        public bool Confirmed { get; set; }
    }

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Lock _lock = new();
    private Attempt? _attempt;
    private bool _open;

    /// <summary>Accetta richieste solo mentre la pagina "Aggiungi un dispositivo" è aperta.</summary>
    public void Open() { lock (_lock) _open = true; }

    public void Close()
    {
        lock (_lock) (_open, _attempt) = (false, null);
    }

    /// <summary>Richiesta da mostrare sul PC, in attesa della conferma.</summary>
    public PairingRequest? Pending
    {
        get { lock (_lock) return Current() is { Code: { } code, Confirmed: false } a ? new(a.Id, a.Name, code) : null; }
    }

    public PairingStart? Start(string name, byte[] commitment)
    {
        lock (_lock)
        {
            if (!_open || Current() is not null || commitment.Length != 32 || string.IsNullOrWhiteSpace(name)) return null;
            var label = new string([.. name.Trim().Where(c => !char.IsControl(c)).Take(40)]);
            _attempt = new Attempt(Guid.NewGuid().ToString("N"), label, commitment, RandomNumberGenerator.GetBytes(32), _clock());
            return new PairingStart(_attempt.Id, _attempt.Nonce);
        }
    }

    public bool Reveal(string id, byte[] nonce)
    {
        lock (_lock)
        {
            if (Current() is not { Code: null } attempt || attempt.Id != id) return false;
            if (!CryptographicOperations.FixedTimeEquals(SHA256.HashData(nonce), attempt.Commitment))
            {
                _attempt = null;
                return false;
            }
            attempt.Code = Code(certificateFingerprint, nonce, attempt.Nonce);
            return true;
        }
    }

    public bool Confirm(string id)
    {
        lock (_lock)
        {
            if (Current() is not { Code: not null } attempt || attempt.Id != id) return false;
            return attempt.Confirmed = true;
        }
    }

    public void Reject(string id)
    {
        lock (_lock) if (_attempt?.Id == id) _attempt = null;
    }

    /// <summary>Vero finché ha senso che il ricevitore continui a chiedere.</summary>
    public bool IsWaiting(string id) { lock (_lock) return Current()?.Id == id; }

    public string? Collect(string id)
    {
        lock (_lock)
        {
            if (Current() is not { Confirmed: true } attempt || attempt.Id != id) return null;
            _attempt = null;
            return devices.Add(attempt.Name);
        }
    }

    public static string Code(byte[] certificateFingerprint, byte[] receiverNonce, byte[] hostNonce)
    {
        var hash = SHA256.HashData([.. "superexp-abbinamento-1"u8, .. certificateFingerprint, .. receiverNonce, .. hostNonce]);
        return (BinaryPrimitives.ReadUInt64BigEndian(hash) % 1_000_000).ToString("D6", CultureInfo.InvariantCulture);
    }

    private Attempt? Current() => _attempt is { } a && _clock() - a.At < Validity ? a : _attempt = null;
}
