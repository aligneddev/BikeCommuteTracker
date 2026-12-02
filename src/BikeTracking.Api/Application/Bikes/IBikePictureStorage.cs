namespace BikeTracking.Api.Application.Bikes;

public interface IBikePictureStorage
{
    Task<string> SaveAsync(long riderId, long bikeId, string filename, Stream stream);

    Task DeleteAsync(string relativePath);

    Task<Stream> GetAsync(string relativePath);
}
