using BikeTracking.Api.Application.Rides;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging.Abstractions;

namespace BikeTracking.Api.Tests.Application;

public sealed partial class RidesApplicationServiceTests
{
    private static async Task<(long riderId, long otherRiderId)> SeedRidersAsync(BikeTrackingDbContext context)
    {
        var a = new UserEntity { DisplayName = "A", NormalizedName = "a", CreatedAtUtc = DateTime.UtcNow };
        var b = new UserEntity { DisplayName = "B", NormalizedName = "b", CreatedAtUtc = DateTime.UtcNow };
        context.Users.AddRange(a, b);
        await context.SaveChangesAsync();
        return (a.UserId, b.UserId);
    }

    private static async Task<BikeEntity> AddBikeAsync(BikeTrackingDbContext context, long riderId, string code, bool retired = false)
    {
        var bike = new BikeEntity
        {
            RiderId = riderId, Name = code, BikeCode = code, IsRetired = retired,
            CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow,
        };
        context.Bikes.Add(bike);
        await context.SaveChangesAsync();
        return bike;
    }

    private static RecordRideService NewRecordService(BikeTrackingDbContext context) =>
        new(context, new StubWeatherLookupService(), NullLogger<RecordRideService>.Instance);

    private static EditRideService NewEditService(BikeTrackingDbContext context) =>
        new(context, new StubWeatherLookupService(), NullLogger<EditRideService>.Instance);

    [Fact]
    public async Task RecordRide_WithOwnActiveBike_SavesBikeId()
    {
        using var context = CreateDbContext();
        var (rider, _) = await SeedRidersAsync(context);
        var bike = await AddBikeAsync(context, rider, "COMM");

        var (rideId, _) = await NewRecordService(context).ExecuteAsync(rider, new RecordRideRequest(DateTime.Now, 10m, BikeId: bike.BikeId));

        Assert.Equal(bike.BikeId, (await context.Rides.SingleAsync(r => r.Id == rideId)).BikeId);
    }

    [Fact]
    public async Task RecordRide_WithoutBike_LeavesBikeNull()
    {
        using var context = CreateDbContext();
        var (rider, _) = await SeedRidersAsync(context);

        var (rideId, _) = await NewRecordService(context).ExecuteAsync(rider, new RecordRideRequest(DateTime.Now, 10m));

        Assert.Null((await context.Rides.SingleAsync(r => r.Id == rideId)).BikeId);
    }

    [Fact]
    public async Task RecordRide_WithForeignUnknownOrRetiredBike_IsRejected()
    {
        using var context = CreateDbContext();
        var (rider, other) = await SeedRidersAsync(context);
        var foreign = await AddBikeAsync(context, other, "FORE");
        var retired = await AddBikeAsync(context, rider, "OLDY", retired: true);
        var service = NewRecordService(context);

        foreach (var bikeId in new long[] { foreign.BikeId, retired.BikeId, 9999 })
        {
            await Assert.ThrowsAsync<ArgumentException>(() =>
                service.ExecuteAsync(rider, new RecordRideRequest(DateTime.Now, 10m, BikeId: bikeId)));
        }
        Assert.Empty(context.Rides);
    }

    private static async Task<RideEntity> AddRideAsync(BikeTrackingDbContext context, long riderId, long? bikeId)
    {
        var ride = new RideEntity
        {
            RiderId = riderId, RideDateTimeLocal = DateTime.Now.AddHours(-1), Miles = 5m,
            BikeId = bikeId, Version = 1, CreatedAtUtc = DateTime.UtcNow,
        };
        context.Rides.Add(ride);
        await context.SaveChangesAsync();
        return ride;
    }

    private static EditRideRequest EditRequest(long? bikeId) =>
        new(DateTime.Now, 5m, null, null, 1, BikeId: bikeId);

    [Fact]
    public async Task EditRide_ChangesBike_AndCanClearIt()
    {
        using var context = CreateDbContext();
        var (rider, _) = await SeedRidersAsync(context);
        var a = await AddBikeAsync(context, rider, "AAAA");
        var b = await AddBikeAsync(context, rider, "BBBB");
        var ride = await AddRideAsync(context, rider, a.BikeId);
        var service = NewEditService(context);

        Assert.True((await service.ExecuteAsync(rider, ride.Id, EditRequest(b.BikeId))).IsSuccess);
        Assert.Equal(b.BikeId, (await context.Rides.SingleAsync()).BikeId);

        var cleared = new EditRideRequest(DateTime.Now, 5m, null, null, 2, BikeId: null);
        Assert.True((await service.ExecuteAsync(rider, ride.Id, cleared)).IsSuccess);
        Assert.Null((await context.Rides.SingleAsync()).BikeId);
    }

    [Fact]
    public async Task EditRide_RejectsForeignOrRetiredBike_ButKeepsAlreadyUsedRetiredBike()
    {
        using var context = CreateDbContext();
        var (rider, other) = await SeedRidersAsync(context);
        var foreign = await AddBikeAsync(context, other, "FORE");
        var retired = await AddBikeAsync(context, rider, "OLDY", retired: true);
        var ride = await AddRideAsync(context, rider, retired.BikeId);
        var service = NewEditService(context);

        var toForeign = await service.ExecuteAsync(rider, ride.Id, EditRequest(foreign.BikeId));
        Assert.Equal("VALIDATION_FAILED", toForeign.Error!.Code);

        var keepRetired = await service.ExecuteAsync(rider, ride.Id, EditRequest(retired.BikeId));
        Assert.True(keepRetired.IsSuccess);
    }

    [Fact]
    public async Task EditRide_RetiredBikeNotAlreadyUsed_IsRejected()
    {
        using var context = CreateDbContext();
        var (rider, _) = await SeedRidersAsync(context);
        var retired = await AddBikeAsync(context, rider, "OLDY", retired: true);
        var ride = await AddRideAsync(context, rider, null);

        var result = await NewEditService(context).ExecuteAsync(rider, ride.Id, EditRequest(retired.BikeId));

        Assert.Equal("VALIDATION_FAILED", result.Error!.Code);
    }

    [Fact]
    public async Task History_ReturnsBikeIdAndCode()
    {
        using var context = CreateDbContext();
        var (rider, _) = await SeedRidersAsync(context);
        var bike = await AddBikeAsync(context, rider, "COMM");
        await AddRideAsync(context, rider, bike.BikeId);
        await AddRideAsync(context, rider, null);

        var history = await new GetRideHistoryService(context, TimeProvider.System).GetRideHistoryAsync(rider, null, null);

        Assert.Equal(bike.BikeId, history.Rides.Single(r => r.BikeId != null).BikeId);
        Assert.Equal("COMM", history.Rides.Single(r => r.BikeId != null).BikeCode);
        Assert.Null(history.Rides.Single(r => r.BikeId == null).BikeCode);
    }
}
