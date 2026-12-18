using Core.Data;
using Microsoft.Extensions.DependencyInjection;

namespace Modules.Shortage;

public static class ShortageModule
{
    public static IServiceCollection AddShortageModule(this IServiceCollection services)
    {
        services.AddSingleton(new ModelAssembly(typeof(ShortageModule).Assembly));
        services.AddScoped<ShortageService>();
        services.AddScoped<ShortageNotifications>();
        return services;
    }
}
