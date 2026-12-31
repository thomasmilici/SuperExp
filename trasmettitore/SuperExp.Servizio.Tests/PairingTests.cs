using System.Security.Cryptography;
using SuperExp.Servizio;

namespace SuperExp.Servizio.Tests;

public sealed class PairingTests : IDisposable
{
    private static readonly byte[] Certificate = SHA256.HashData("certificato"u8);
    private readonly string _file = Path.Combine(Path.GetTempPath(), Path.GetRandomFileName());
    private DateTimeOffset _now = DateTimeOffset.UnixEpoch;
    private readonly DeviceRegistry _devices;
    private readonly Pairing _pairing;
    private readonly byte[] _nonce = RandomNumberGenerator.GetBytes(32);

    public PairingTests()
    {
        _devices = new DeviceRegistry(_file);
        _pairing = new Pairing(Certificate, _devices, () => _now);
    }

    public void Dispose() => File.Delete(_file);

    private (string Id, string Code) Exchange(byte[]? certificateSeen = null)
    {
        var start = _pairing.Start("TV", SHA256.HashData(_nonce))!;
        Assert.True(_pairing.Reveal(start.Id, _nonce));
        return (start.Id, Pairing.Code(certificateSeen ?? Certificate, _nonce, start.Nonce));
    }

    [Fact]
    public void I_due_schermi_mostrano_lo_stesso_codice_e_dopo_la_conferma_arriva_il_token()
    {
        _pairing.Open();
        var (id, code) = Exchange();
        Assert.Equal(code, _pairing.Pending!.Code);
        Assert.Matches("^[0-9]{6}$", code);
        Assert.Null(_pairing.Collect(id));
        Assert.True(_pairing.Confirm(id));
        var token = _pairing.Collect(id)!;
        Assert.Equal("TV", _devices.Find(token)!.Name);
    }

    // Stesso valore nei test del ricevitore: le due app devono calcolare lo stesso codice.
    [Fact]
    public void Il_codice_e_quello_concordato_con_il_ricevitore() =>
        Assert.Equal("303274", Pairing.Code([.. Enumerable.Repeat((byte)1, 32)], [.. Enumerable.Repeat((byte)2, 32)], [.. Enumerable.Repeat((byte)3, 32)]));

    [Fact]
    public void Con_un_intermediario_il_codice_cambia()
    {
        _pairing.Open();
        var (_, code) = Exchange(SHA256.HashData("certificato di un altro"u8));
        Assert.NotEqual(code, _pairing.Pending!.Code);
    }

    [Fact]
    public void Se_la_pagina_non_e_aperta_nessuno_si_abbina() => Assert.Null(_pairing.Start("TV", SHA256.HashData(_nonce)));

    [Fact]
    public void Chi_cambia_il_numero_dopo_l_impegno_viene_rifiutato()
    {
        _pairing.Open();
        var start = _pairing.Start("TV", SHA256.HashData(_nonce))!;
        Assert.False(_pairing.Reveal(start.Id, RandomNumberGenerator.GetBytes(32)));
        Assert.False(_pairing.Reveal(start.Id, _nonce));
        Assert.Null(_pairing.Pending);
    }

    [Fact]
    public void Un_secondo_dispositivo_non_scalza_quello_in_attesa()
    {
        _pairing.Open();
        var (id, _) = Exchange();
        Assert.Null(_pairing.Start("Altro", SHA256.HashData(_nonce)));
        Assert.Equal(id, _pairing.Pending!.Id);
    }

    [Fact]
    public void Dopo_due_minuti_non_si_conferma_piu()
    {
        _pairing.Open();
        var (id, _) = Exchange();
        _now += TimeSpan.FromMinutes(2);
        Assert.False(_pairing.Confirm(id));
        Assert.Null(_pairing.Collect(id));
    }

    [Fact]
    public void Il_token_si_ritira_una_volta_sola()
    {
        _pairing.Open();
        var (id, _) = Exchange();
        _pairing.Confirm(id);
        Assert.NotNull(_pairing.Collect(id));
        Assert.Null(_pairing.Collect(id));
    }

    [Fact]
    public void Il_token_vale_anche_dopo_il_riavvio_ma_nel_file_non_c_e()
    {
        var token = _devices.Add("TV");
        Assert.DoesNotContain(token, File.ReadAllText(_file));
        Assert.Equal("TV", new DeviceRegistry(_file).Find(token)!.Name);
    }

    [Fact]
    public void Un_dispositivo_rimosso_non_entra_piu()
    {
        var token = _devices.Add("TV");
        _devices.Remove(_devices.All.Single().Id);
        Assert.Null(_devices.Find(token));
        Assert.Null(new DeviceRegistry(_file).Find(token));
    }

    [Fact]
    public void Un_file_dei_dispositivi_rovinato_non_blocca_il_programma()
    {
        File.WriteAllText(_file, "{");
        Assert.Empty(new DeviceRegistry(_file).All);
    }
}
