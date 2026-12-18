using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Core;

public static class CoreServices
{
    public static IServiceCollection AddCore(this IServiceCollection services, string connectionString)
    {
        services.AddSingleton(new ModelAssembly(typeof(CoreServices).Assembly));
        // Migrations live in Api because it is the only project that sees every module's entities.
        services.AddDbContext<AppDbContext>(options =>
            options.UseNpgsql(connectionString, npgsql => npgsql.MigrationsAssembly("Api")));
        services.AddScoped<BranchContext>();
        return services;
    }
}
