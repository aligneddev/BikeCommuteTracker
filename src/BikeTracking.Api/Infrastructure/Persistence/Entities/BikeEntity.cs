namespace BikeTracking.Api.Infrastructure.Persistence.Entities;

public sealed class BikeEntity
{
    public long BikeId { get; set; }

    public long RiderId { get; set; }

    public required string Name { get; set; }

    /// <summary>Four uppercase letters, unique per rider.</summary>
    public required string BikeCode { get; set; }

    public string? SerialNumber { get; set; }

    public string? PicturePath { get; set; }

    public decimal StartingMiles { get; set; }

    public bool IsRetired { get; set; }

    public DateTime CreatedAtUtc { get; set; }

    public DateTime UpdatedAtUtc { get; set; }

    public int Version { get; set; } = 1;
}
