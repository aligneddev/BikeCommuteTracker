using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence.Entities;

namespace BikeTracking.Api.Application.Bikes;

public static class MilesByBikeBuilder
{
    /// <summary>
    /// Pie slices of miles per bike. A rider with no bikes gets an empty list (nothing to compare);
    /// otherwise rides without a bike appear as an "Unassigned" slice (null BikeId).
    /// </summary>
    public static IReadOnlyList<MilesByBikeItem> Build(
        IReadOnlyList<RideEntity> rides,
        IReadOnlyList<BikeEntity> bikes,
        bool includeStartingMiles
    )
    {
        if (bikes.Count == 0)
        {
            return [];
        }

        var rideMiles = rides
            .Where(r => r.BikeId is not null)
            .GroupBy(r => r.BikeId!.Value)
            .ToDictionary(g => g.Key, g => g.Sum(r => r.Miles));
        var unassigned = rides.Where(r => r.BikeId is null).Sum(r => r.Miles);

        var slices = bikes
            .Select(b => new MilesByBikeItem(
                b.BikeId,
                b.BikeCode,
                b.Name,
                rideMiles.GetValueOrDefault(b.BikeId) + (includeStartingMiles ? b.StartingMiles : 0m)
            ))
            .ToList();

        if (unassigned > 0)
        {
            slices.Add(new MilesByBikeItem(null, "Unassigned", "Unassigned", unassigned));
        }

        return [.. slices.Where(s => s.Miles > 0).OrderByDescending(s => s.Miles)];
    }
}
