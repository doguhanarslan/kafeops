using Core.Data;
using Microsoft.Extensions.DependencyInjection;

namespace Modules.Attendance;

public static class AttendanceModule
{
    public static IServiceCollection AddAttendanceModule(this IServiceCollection services) =>
        services.AddSingleton(new ModelAssembly(typeof(AttendanceModule).Assembly));
}
