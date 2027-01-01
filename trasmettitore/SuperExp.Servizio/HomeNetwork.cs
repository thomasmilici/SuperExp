using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;

namespace SuperExp.Servizio;

/// <summary>SuperExp risponde solo agli indirizzi della rete privata, qualunque cosa dica il router.</summary>
public static class HomeNetwork
{
    private static readonly IPNetwork[] Private =
    [
        IPNetwork.Parse("10.0.0.0/8"), IPNetwork.Parse("172.16.0.0/12"), IPNetwork.Parse("192.168.0.0/16"), IPNetwork.Parse("169.254.0.0/16"),
        IPNetwork.Parse("fe80::/10"), IPNetwork.Parse("fc00::/7"),
    ];

    /// <summary>Indirizzi IPv4 di questo PC nella rete di casa, da scrivere a mano su un dispositivo che non lo trova. Solo le schede con un router: le altre sono virtuali.</summary>
    public static IReadOnlyList<string> Own() =>
        [.. NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .Select(n => n.GetIPProperties())
            .Where(p => p.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork))
            .SelectMany(p => p.UnicastAddresses)
            .Select(a => a.Address)
            .Where(a => a.AddressFamily == AddressFamily.InterNetwork && Contains(a))
            .Select(a => a.ToString())];

    public static bool Contains(IPAddress? address)
    {
        if (address is null) return false;
        if (address.IsIPv4MappedToIPv6) address = address.MapToIPv4();
        return IPAddress.IsLoopback(address)
            || address.AddressFamily is AddressFamily.InterNetwork or AddressFamily.InterNetworkV6 && Private.Any(n => n.Contains(address));
    }
}
