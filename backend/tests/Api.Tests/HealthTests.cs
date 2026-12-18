using System.Net;
using Core.Data;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Api.Tests;

// Requires the docker compose database. Uses its own database so dev data is never touched.
public class HealthTests
{
    private static WebApplicationFactory<Program> CreateApp(int port = 5432) =>
        new WebApplicationFactory<Program>().WithWebHostBuilder(builder => builder.UseSetting(
            "ConnectionStrings:Default",
            $"Host=127.0.0.1;Port={port};Database=app_test;Username=app;Password=app_dev;Timeout=3"));

    [Fact]
    public async Task Returns_ok_after_migrations_are_applied()
    {
        await using var app = CreateApp();
        using var scope = app.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.Database.MigrateAsync();

        var response = await app.CreateClient().GetAsync("/health");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.NotEmpty(await db.Database.GetAppliedMigrationsAsync());
    }

    [Fact]
    public async Task Returns_503_when_database_is_unreachable()
    {
        await using var app = CreateApp(port: 1);

        var response = await app.CreateClient().GetAsync("/health");

        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }
}
