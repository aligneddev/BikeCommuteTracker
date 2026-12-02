using BikeTracking.Api.Application.Dashboard;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Application.Dashboard;

public sealed class MilesByBikeDashboardTests : IDisposable
{
    private readonly BikeTrackingDbContext _db = new(
        new DbContextOptionsBuilder<BikeTrackingDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);

    public void Dispose() => _db.Dispose();

    private BikeEntity AddBike(long rider, string code, decimal start = 0m, bool retired = false)
    {
        var bike = new BikeEntity { RiderId = rider, Name = code + " bike", BikeCode = code, StartingMiles = start, IsRetired = retired, CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow };
        _db.Bikes.Add(bike);
        _db.SaveChanges();
        return bike;
    }

    private void AddRide(long rider, int year, decimal miles, long? bikeId) =>
        _db.Rides.Add(new RideEntity { RiderId = rider, RideDateTimeLocal = new DateTime(year, 6, 1, 8, 0, 0), Miles = miles, BikeId = bikeId, CreatedAtUtc = DateTime.UtcNow });

    private (long, long) SeedRiders()
    {
        var a = new UserEntity { DisplayName = "a", NormalizedName = "a", CreatedAtUtc = DateTime.UtcNow };
        var b = new UserEntity { DisplayName = "b", NormalizedName = "b", CreatedAtUtc = DateTime.UtcNow };
        _db.Users.AddRange(a, b);
        _db.SaveChanges();
        return (a.UserId, b.UserId);
    }

    [Fact]
    public async Task YearStats_ReturnsSelectedYearRideMilesPerBike_WithUnassigned_ExcludingStartingMilesAndOtherRiders()
    {
        var (rider, other) = SeedRiders();
        var comm = AddBike(rider, "COMM", start: 500m);
        var road = AddBike(rider, "ROAD");
        var foreign = AddBike(other, "FORE");
        AddRide(rider, 2025, 10m, comm.BikeId);
        AddRide(rider, 2025, 5m, comm.BikeId);
        AddRide(rider, 2025, 7m, road.BikeId);
        AddRide(rider, 2025, 3m, null);
        AddRide(rider, 2024, 99m, comm.BikeId); // other year
        AddRide(other, 2025, 50m, foreign.BikeId);
        _db.SaveChanges();

        var result = await new GetYearStatsDashboardService(_db, TimeProvider.System).GetAsync(rider, 2025);

        var slices = result.MilesByBike!;
        Assert.Equal(15m, slices.Single(s => s.BikeCode == "COMM").Miles);
        Assert.Equal(comm.BikeId, slices.Single(s => s.BikeCode == "COMM").BikeId);
        Assert.Equal(7m, slices.Single(s => s.BikeCode == "ROAD").Miles);
        var unassigned = slices.Single(s => s.BikeId is null);
        Assert.Equal(3m, unassigned.Miles);
        Assert.Equal(3, slices.Count);
    }

    [Fact]
    public async Task YearStats_WithNoBikes_ReturnsEmptyList()
    {
        var (rider, _) = SeedRiders();
        AddRide(rider, 2025, 4m, null);
        _db.SaveChanges();

        var result = await new GetYearStatsDashboardService(_db, TimeProvider.System).GetAsync(rider, 2025);

        // Unassigned alone is not a meaningful pie; the page shows its empty state.
        Assert.Empty(result.MilesByBike!);
    }

    [Fact]
    public async Task Advanced_ReturnsAllTimeStartingPlusRideMiles_IncludingRetired_UnassignedRideMilesOnly()
    {
        var (rider, _) = SeedRiders();
        var comm = AddBike(rider, "COMM", start: 100m);
        var old = AddBike(rider, "OLDY", start: 40m, retired: true);
        AddRide(rider, 2023, 10m, comm.BikeId);
        AddRide(rider, 2025, 5m, comm.BikeId);
        AddRide(rider, 2025, 8m, null);
        _db.SaveChanges();

        var result = await new GetAdvancedDashboardService(_db, TimeProvider.System).GetAsync(rider);

        var slices = result.MilesByBike!;
        Assert.Equal(115m, slices.Single(s => s.BikeCode == "COMM").Miles);
        Assert.Equal(40m, slices.Single(s => s.BikeId == old.BikeId).Miles);
        Assert.Equal(8m, slices.Single(s => s.BikeId is null).Miles);
    }

    [Fact]
    public async Task MainDashboard_ResponseHasNoBikeData()
    {
        var (rider, _) = SeedRiders();
        AddBike(rider, "COMM");

        var response = await new GetDashboardService(_db, TimeProvider.System).GetAsync(rider);

        Assert.DoesNotContain(
            typeof(DashboardResponse).GetProperties(),
            p => p.Name.Contains("Bike", StringComparison.OrdinalIgnoreCase));
    }
}
