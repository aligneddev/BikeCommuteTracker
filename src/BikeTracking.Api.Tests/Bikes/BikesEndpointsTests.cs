using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using BikeTracking.Api.Application.Bikes;
using BikeTracking.Api.Contracts;
using BikeTracking.Api.Endpoints;
using BikeTracking.Api.Infrastructure.Bikes;
using BikeTracking.Api.Infrastructure.Persistence;
using BikeTracking.Api.Infrastructure.Persistence.Entities;
using BikeTracking.Api.Infrastructure.Security;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;

namespace BikeTracking.Api.Tests.Bikes;

public sealed class BikesEndpointsTests
{
    private static readonly UpsertBikeRequest Commuter = new("Commuter", "COMM", null, 0m);

    [Fact]
    public async Task AllRoutes_RequireAuthentication()
    {
        await using var host = await BikesApiHost.StartAsync();

        Assert.Equal(HttpStatusCode.Unauthorized, (await host.Client.GetAsync("/api/bikes")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await host.Client.PostAsJsonAsync("/api/bikes", Commuter)).StatusCode);
    }

    [Fact]
    public async Task Create_Then_List_ReturnsBike()
    {
        await using var host = await BikesApiHost.StartAsync();
        var rider = await host.SeedUserAsync("a");

        var created = await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter));
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);

        var list = await (await host.SendAsync(rider, HttpMethod.Get, "/api/bikes")).Content.ReadFromJsonAsync<BikesResponse>();
        Assert.Equal("COMM", Assert.Single(list!.Bikes).BikeCode);
    }

    [Fact]
    public async Task Create_Duplicate_Returns409_AndMalformed_Returns400()
    {
        await using var host = await BikesApiHost.StartAsync();
        var rider = await host.SeedUserAsync("a");
        await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter));

        var dup = await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter with { BikeCode = "comm" }));
        var bad = await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter with { BikeCode = "AB1C" }));

        Assert.Equal(HttpStatusCode.Conflict, dup.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, bad.StatusCode);
    }

    [Fact]
    public async Task OtherRidersBike_Returns404_ForGetPutDeleteAndPicture()
    {
        await using var host = await BikesApiHost.StartAsync();
        var owner = await host.SeedUserAsync("owner");
        var other = await host.SeedUserAsync("other");
        var bikeId = (await (await host.SendAsync(owner, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter)))
            .Content.ReadFromJsonAsync<CreateBikeResponse>())!.Bike.BikeId;

        Assert.Equal(HttpStatusCode.NotFound, (await host.SendAsync(other, HttpMethod.Get, $"/api/bikes/{bikeId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await host.SendAsync(other, HttpMethod.Put, $"/api/bikes/{bikeId}", JsonContent.Create(Commuter))).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await host.SendAsync(other, HttpMethod.Delete, $"/api/bikes/{bikeId}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await host.SendAsync(other, HttpMethod.Get, $"/api/bikes/{bikeId}/picture")).StatusCode);
    }

    [Fact]
    public async Task Picture_RoundTrip_AndHasPictureFlag()
    {
        await using var host = await BikesApiHost.StartAsync();
        var rider = await host.SeedUserAsync("a");
        var bikeId = (await (await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter)))
            .Content.ReadFromJsonAsync<CreateBikeResponse>())!.Bike.BikeId;
        byte[] bytes = [1, 2, 3, 4];

        var put = await host.SendAsync(rider, HttpMethod.Put, $"/api/bikes/{bikeId}/picture", Multipart(bytes, "image/png", "b.png"));
        Assert.Equal(HttpStatusCode.NoContent, put.StatusCode);

        var get = await host.SendAsync(rider, HttpMethod.Get, $"/api/bikes/{bikeId}/picture");
        Assert.Equal("image/png", get.Content.Headers.ContentType!.MediaType);
        Assert.Equal(bytes, await get.Content.ReadAsByteArrayAsync());
        var bike = await (await host.SendAsync(rider, HttpMethod.Get, $"/api/bikes/{bikeId}")).Content.ReadFromJsonAsync<BikeDto>();
        Assert.True(bike!.HasPicture);

        Assert.Equal(HttpStatusCode.NoContent, (await host.SendAsync(rider, HttpMethod.Delete, $"/api/bikes/{bikeId}/picture")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await host.SendAsync(rider, HttpMethod.Get, $"/api/bikes/{bikeId}/picture")).StatusCode);
    }

    [Fact]
    public async Task Picture_RejectsWrongTypeAndOversize()
    {
        await using var host = await BikesApiHost.StartAsync();
        var rider = await host.SeedUserAsync("a");
        var bikeId = (await (await host.SendAsync(rider, HttpMethod.Post, "/api/bikes", JsonContent.Create(Commuter)))
            .Content.ReadFromJsonAsync<CreateBikeResponse>())!.Bike.BikeId;

        var gif = await host.SendAsync(rider, HttpMethod.Put, $"/api/bikes/{bikeId}/picture", Multipart([1], "image/gif", "b.gif"));
        var big = await host.SendAsync(rider, HttpMethod.Put, $"/api/bikes/{bikeId}/picture", Multipart(new byte[5 * 1024 * 1024 + 1], "image/png", "b.png"));

        Assert.Equal(HttpStatusCode.BadRequest, gif.StatusCode);
        Assert.Equal(BikeCodes.UnsupportedPicture, (await gif.Content.ReadFromJsonAsync<ErrorResponse>())!.Code);
        Assert.Equal(HttpStatusCode.RequestEntityTooLarge, big.StatusCode);
    }

    private static MultipartFormDataContent Multipart(byte[] bytes, string contentType, string fileName)
    {
        var file = new ByteArrayContent(bytes);
        file.Headers.ContentType = new MediaTypeHeaderValue(contentType);
        return new MultipartFormDataContent { { file, "picture", fileName } };
    }

    private sealed class BikesApiHost(WebApplication app, string picturesDir, SqliteConnection connection) : IAsyncDisposable
    {
        public HttpClient Client { get; } = app.GetTestClient();

        public static async Task<BikesApiHost> StartAsync()
        {
            var picturesDir = Path.Combine(Path.GetTempPath(), "bike-pictures-" + Guid.NewGuid().ToString("N"));
            var builder = WebApplication.CreateBuilder();
            builder.WebHost.UseTestServer();
            var connection = new SqliteConnection("Data Source=:memory:");
            connection.Open();
            builder.Services.AddDbContext<BikeTrackingDbContext>(o => o.UseSqlite(connection));
            builder.Services.AddScoped<IBikeService, BikeService>();
            builder.Services.AddSingleton<IBikePictureStorage>(new FileSystemBikePictureStorage(picturesDir));
            builder.Services.AddAuthentication(UserIdHeaderAuthenticationHandler.SchemeName)
                .AddScheme<UserIdHeaderAuthenticationSchemeOptions, UserIdHeaderAuthenticationHandler>(
                    UserIdHeaderAuthenticationHandler.SchemeName, _ => { });
            builder.Services.AddAuthorization();

            var app = builder.Build();
            app.UseAuthentication();
            app.UseAuthorization();
            app.MapBikesEndpoints();
            using (var scope = app.Services.CreateScope())
            {
                scope.ServiceProvider.GetRequiredService<BikeTrackingDbContext>().Database.EnsureCreated();
            }
            await app.StartAsync();
            return new BikesApiHost(app, picturesDir, connection);
        }

        public async Task<long> SeedUserAsync(string name)
        {
            using var scope = app.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<BikeTrackingDbContext>();
            var user = new UserEntity { DisplayName = name, NormalizedName = name, CreatedAtUtc = DateTime.UtcNow };
            db.Users.Add(user);
            await db.SaveChangesAsync();
            return user.UserId;
        }

        public Task<HttpResponseMessage> SendAsync(long riderId, HttpMethod method, string url, HttpContent? content = null)
        {
            var request = new HttpRequestMessage(method, url) { Content = content };
            request.Headers.Add("X-User-Id", riderId.ToString());
            return Client.SendAsync(request);
        }

        public async ValueTask DisposeAsync()
        {
            Client.Dispose();
            await app.StopAsync();
            await app.DisposeAsync();
            connection.Dispose();
            if (Directory.Exists(picturesDir)) Directory.Delete(picturesDir, true);
        }
    }
}
