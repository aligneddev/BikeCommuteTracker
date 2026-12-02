using BikeTracking.Api.Application.Bikes;
using BikeTracking.Api.Contracts;

namespace BikeTracking.Api.Tests.Bikes;

public sealed class BikeRulesTests
{
    private static UpsertBikeRequest Request(
        string name = "Commuter",
        string code = "COMM",
        string? serial = null,
        decimal startingMiles = 0m
    ) => new(name, code, serial, startingMiles);

    [Theory]
    [InlineData("comm", "COMM")]
    [InlineData("  Abcd ", "ABCD")]
    public void NormalizeCode_TrimsAndUppercases(string input, string expected) =>
        Assert.Equal(expected, BikeRules.NormalizeCode(input));

    [Theory]
    [InlineData("COMM", true)]
    [InlineData("comm", true)] // normalized before checking
    [InlineData("COM", false)]
    [InlineData("COMMU", false)]
    [InlineData("AB1C", false)]
    [InlineData("AB C", false)]
    [InlineData("", false)]
    public void Validate_BikeCodeFormat(string code, bool valid) =>
        Assert.Equal(valid, BikeRules.Validate(Request(code: code)) is null);

    [Fact]
    public void Validate_AcceptsValidRequest() =>
        Assert.Null(BikeRules.Validate(Request(serial: "SN123", startingMiles: 100m)));

    [Theory]
    [InlineData("")]
    [InlineData("   ")]
    public void Validate_RejectsBlankName(string name) =>
        Assert.NotNull(BikeRules.Validate(Request(name: name)));

    [Fact]
    public void Validate_RejectsNameOver60() =>
        Assert.NotNull(BikeRules.Validate(Request(name: new string('x', 61))));

    [Fact]
    public void Validate_RejectsSerialOver60() =>
        Assert.NotNull(BikeRules.Validate(Request(serial: new string('x', 61))));

    [Fact]
    public void Validate_RejectsNegativeStartingMiles() =>
        Assert.NotNull(BikeRules.Validate(Request(startingMiles: -0.1m)));
}
