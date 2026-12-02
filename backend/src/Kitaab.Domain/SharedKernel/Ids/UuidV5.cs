using System.Security.Cryptography;
using System.Text;

namespace Kitaab.Domain.SharedKernel.Ids;

/// <summary>
/// UUIDv5 (RFC 9562 §5.5). Hand-written because <see cref="Guid"/>'s internal layout is mixed-endian:
/// the namespace is hashed in network byte order, and the result is read back in network byte order.
/// </summary>
public static class UuidV5
{
    public static Guid Create(Guid namespaceId, string name)
    {
        ArgumentNullException.ThrowIfNull(name);

        var nameBytes = Encoding.UTF8.GetBytes(name);
        var input = new byte[16 + nameBytes.Length];
        namespaceId.TryWriteBytes(input.AsSpan(0, 16), bigEndian: true, out _);
        nameBytes.CopyTo(input, 16);

        Span<byte> hash = stackalloc byte[20];
#pragma warning disable CA5350 // RFC 9562 defines UUIDv5 with SHA-1. It derives identifiers; it isn't used for security.
        SHA1.HashData(input, hash);
#pragma warning restore CA5350

        hash[6] = (byte)((hash[6] & 0x0F) | 0x50); // version 5
        hash[8] = (byte)((hash[8] & 0x3F) | 0x80); // RFC 9562 variant
        return new Guid(hash[..16], bigEndian: true);
    }
}
