using System.Net;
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

    public static bool Contains(IPAddress? address)
    {
        if (address is null) return false;
        if (address.IsIPv4MappedToIPv6) address = address.MapToIPv4();
        return IPAddress.IsLoopback(address)
            || address.AddressFamily is AddressFamily.InterNetwork or AddressFamily.InterNetworkV6 && Private.Any(n => n.Contains(address));
    }
}
