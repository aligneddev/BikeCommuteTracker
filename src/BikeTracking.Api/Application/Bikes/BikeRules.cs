using System.Text.RegularExpressions;
using BikeTracking.Api.Contracts;

namespace BikeTracking.Api.Application.Bikes;

public static partial class BikeRules
{
    public const int MaxNameLength = 60;
    public const int MaxSerialLength = 60;

    [GeneratedRegex("^[A-Z]{4}$")]
    private static partial Regex CodePattern();

    public static string NormalizeCode(string? code) => (code ?? string.Empty).Trim().ToUpperInvariant();

    /// <summary>Returns a validation message, or null when the request is valid.</summary>
    public static string? Validate(UpsertBikeRequest request)
    {
        var name = request.Name?.Trim();
        if (string.IsNullOrEmpty(name) || name.Length > MaxNameLength)
        {
            return $"Name is required and must be at most {MaxNameLength} characters.";
        }

        if (!CodePattern().IsMatch(NormalizeCode(request.BikeCode)))
        {
            return "Bike ID must be exactly 4 letters (A-Z).";
        }

        if (request.SerialNumber is { Length: > MaxSerialLength })
        {
            return $"Serial number must be at most {MaxSerialLength} characters.";
        }

        if (request.StartingMiles < 0)
        {
            return "Starting miles must be 0 or greater.";
        }

        return null;
    }
}
