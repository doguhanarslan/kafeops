using Core.Data;
using Microsoft.Extensions.DependencyInjection;

namespace Modules.Waste;

public static class WasteModule
{
    public static IServiceCollection AddWasteModule(this IServiceCollection services) =>
        services.AddSingleton(new ModelAssembly(typeof(WasteModule).Assembly));
}
