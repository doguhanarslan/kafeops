using Core.Data;
using Core.Notifications;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Api.Tests;

// Requires the docker compose database. Uses its own database so dev data is never touched.
public class TestApp : WebApplicationFactory<Program>, IAsyncLifetime
{
    // Test classes run in parallel, each with its own app; only one may create and migrate the database.
    private static readonly SemaphoreSlim MigrationLock = new(1);

    public FakePushSender Push { get; } = new();

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("ConnectionStrings:Default", ConnectionString(port: 5432));
        builder.ConfigureTestServices(services => services.AddSingleton<IPushSender>(Push));
    }

    public static string ConnectionString(int port) =>
        $"Host=127.0.0.1;Port={port};Database=app_test;Username=app;Password=app_dev;Timeout=3";

    public async Task InitializeAsync()
    {
        await MigrationLock.WaitAsync();
        try
        {
            using var scope = Services.CreateScope();
            await scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.MigrateAsync();
        }
        finally
        {
            MigrationLock.Release();
        }
    }

    Task IAsyncLifetime.DisposeAsync() => Task.CompletedTask;
}
