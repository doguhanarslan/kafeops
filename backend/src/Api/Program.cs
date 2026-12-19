using Api.Attendance;
using Api.Auth;
using Api.Catalog;
using Api.Notifications;
using Api.Shortages;
using Api.Tenancy;
using Api.Waste;
using Core;
using Core.Data;
using Microsoft.EntityFrameworkCore;
using Modules.Attendance;
using Modules.Shortage;
using Modules.Waste;

var builder = WebApplication.CreateBuilder(args);

var connectionString = builder.Configuration.GetConnectionString("Default")
    ?? throw new InvalidOperationException("Connection string 'Default' is not configured.");

builder.Services.AddCore(connectionString);
builder.Services.AddShortageModule();
builder.Services.AddAttendanceModule();
builder.Services.AddWasteModule();
builder.Services.AddAuth(builder.Configuration);
builder.Services.AddPush(builder.Configuration);
builder.Services.AddValidation();

var app = builder.Build();

// For a server with a single instance; locally migrations are applied by hand.
if (app.Configuration.GetValue<bool>("MigrateOnStart"))
{
    using var scope = app.Services.CreateScope();
    await scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.MigrateAsync();
}

app.UseAuthentication();
app.UseAuthorization();

app.MapGet("/health", async (AppDbContext db, CancellationToken ct) =>
    await db.Database.CanConnectAsync(ct)
        ? Results.Ok(new { status = "ok" })
        : Results.Json(new { status = "database unavailable" }, statusCode: StatusCodes.Status503ServiceUnavailable))
    .AllowAnonymous();

app.MapAuthEndpoints();
app.MapTenancyEndpoints();
app.MapStaffEndpoints();
app.MapDeviceEndpoints();
app.MapCatalogEndpoints();
app.MapShortageEndpoints();
app.MapAttendanceEndpoints();
app.MapWasteEndpoints();

app.Run();
