using System.Net;
using Microsoft.AspNetCore.Hosting;

namespace Api.Tests;

public class HealthTests(TestApp app) : IClassFixture<TestApp>
{
    [Fact]
    public async Task Returns_ok_when_database_is_reachable()
    {
        var response = await app.CreateClient().GetAsync("/health");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Returns_503_when_database_is_unreachable()
    {
        await using var broken = app.WithWebHostBuilder(builder =>
            builder.UseSetting("ConnectionStrings:Default", TestApp.ConnectionString(port: 1)));

        var response = await broken.CreateClient().GetAsync("/health");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }
}
