using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Bikes;

/// <summary>In-memory SQLite (not the EF in-memory provider) so transactions and ExecuteUpdate work.</summary>
internal sealed class BikeTestDb : IDisposable
{
    private readonly SqliteConnection _connection = new("Data Source=:memory:");

    public BikeTrackingDbContext Context { get; }

    public BikeTestDb()
    {
        _connection.Open();
        Context = new BikeTrackingDbContext(
            new DbContextOptionsBuilder<BikeTrackingDbContext>().UseSqlite(_connection).Options
        );
        Context.Database.EnsureCreated();
    }

    public async Task<long> AddRiderAsync(string name)
    {
        var user = new UserEntity
        {
            DisplayName = name,
            NormalizedName = name.ToLowerInvariant(),
            CreatedAtUtc = DateTime.UtcNow,
        };
        Context.Users.Add(user);
        await Context.SaveChangesAsync();
        return user.UserId;
    }

    public async Task<int> AddRideAsync(long riderId, decimal miles, long? bikeId = null, int year = 2026)
    {
        var ride = new RideEntity
        {
            RiderId = riderId,
            RideDateTimeLocal = new DateTime(year, 6, 1, 8, 0, 0),
            Miles = miles,
            BikeId = bikeId,
            CreatedAtUtc = DateTime.UtcNow,
        };
        Context.Rides.Add(ride);
        await Context.SaveChangesAsync();
        return ride.Id;
    }

    public void Dispose()
    {
        Context.Dispose();
        _connection.Dispose();
    }
}
