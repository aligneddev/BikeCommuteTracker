namespace BikeTracking.Api.Contracts;

public static class BikeCodes
{
    public const string ValidationFailed = "VALIDATION_FAILED";
    public const string DuplicateBikeCode = "DUPLICATE_BIKE_CODE";
    public const string BikeHasReferences = "BIKE_HAS_REFERENCES";
    public const string NotFound = "NOT_FOUND";
    public const string UnsupportedPicture = "UNSUPPORTED_PICTURE";
}

public sealed record BikeDto(
    long BikeId,
    string Name,
    string BikeCode,
    string? SerialNumber,
    bool HasPicture,
    decimal StartingMiles,
    decimal RideMiles,
    decimal TotalMiles,
    int RideCount,
    bool IsRetired,
    int Version
);

public sealed record BikesResponse(IReadOnlyList<BikeDto> Bikes, long? LastUsedBikeId);

public sealed record UpsertBikeRequest(
    string Name,
    string BikeCode,
    string? SerialNumber,
    decimal StartingMiles,
    bool? IsRetired = null,
    bool? AssignPastRides = null
);

public sealed record CreateBikeResponse(BikeDto Bike, int AssignedRideCount);

/// <summary>One pie slice. BikeId is null for the "Unassigned" slice.</summary>
public sealed record MilesByBikeItem(long? BikeId, string BikeCode, string Name, decimal Miles);
