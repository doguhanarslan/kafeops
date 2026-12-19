using System.Net;
using System.Net.Http.Json;
using Api.Waste;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Modules.Waste;

namespace Api.Tests;

public class WasteTests(TestApp app) : IClassFixture<TestApp>
{
    private static readonly string Today = DateTime.UtcNow.AddHours(3).ToString("yyyy-MM-dd"); // Turkish time.

    private static async Task<HttpStatusCode> RecordAsync(
        HttpClient client, Guid productId, decimal quantity = 1, string? note = null) =>
        (await client.PostAsJsonAsync("/waste", new RecordWasteRequest(productId, quantity, WasteReason.Expired, note))).StatusCode;

    private static async Task<List<WasteResponse>> ListAsync(HttpClient client, string? from = null, string? to = null) =>
        await (await client.GetAsync($"/waste?from={from ?? Today}&to={to ?? Today}")).ReadAsync<List<WasteResponse>>();

    [Fact]
    public async Task Staff_records_waste_and_the_manager_can_delete_a_mistake()
    {
        var team = await app.NewTeamAsync();

        Assert.Equal(HttpStatusCode.NoContent, await RecordAsync(team.Staff, team.Milk, 2.5m, " Dolapta kalmış "));
        Assert.Equal(HttpStatusCode.NoContent, await RecordAsync(team.Manager, team.Milk));

        var entries = await ListAsync(team.Owner);
        Assert.Equal([1m, 2.5m], entries.Select(e => e.Quantity)); // Newest first.
        Assert.Equal(("Süt", Unit.Liter, WasteReason.Expired, "Dolapta kalmış", "Test User"),
            (entries[1].ProductName, entries[1].Unit, entries[1].Reason, entries[1].Note, entries[1].RecordedBy));

        Assert.Equal(HttpStatusCode.NoContent, (await team.Manager.DeleteAsync($"/waste/{entries[0].Id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await team.Manager.DeleteAsync($"/waste/{entries[0].Id}")).StatusCode);
        Assert.Equal(entries[1].Id, Assert.Single(await ListAsync(team.Manager)).Id);
    }

    [Fact]
    public async Task Unit_can_differ_from_the_product_and_defaults_to_it()
    {
        var team = await app.NewTeamAsync();
        foreach (var unit in new[] { "Piece", "Case", "Milliliter", null })
            (await team.Staff.PostAsJsonAsync("/waste", new { productId = team.Cups, quantity = 3, reason = "Broken", unit }))
                .EnsureSuccessStatusCode();

        Assert.Equal([Unit.Pack, Unit.Milliliter, Unit.Case, Unit.Piece], (await ListAsync(team.Owner)).Select(e => e.Unit));
        Assert.Equal(HttpStatusCode.BadRequest, (await team.Staff.PostAsJsonAsync("/waste",
            new { productId = team.Cups, quantity = 3, reason = "Broken", unit = "Nonsense" })).StatusCode);
    }

    [Fact]
    public async Task Days_are_counted_in_turkish_time()
    {
        var team = await app.NewTeamAsync();
        using (var scope = app.Services.CreateScope())
        {
            scope.ServiceProvider.GetRequiredService<BranchContext>().BranchId = team.BranchId;
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var userId = await db.Memberships.Select(m => m.UserId).FirstAsync();
            // 1 March 00:00 in Turkey is 28 February 21:00 UTC.
            var start = new DateTime(2026, 2, 28, 21, 0, 0, DateTimeKind.Utc);
            var times = new[] { start.AddMinutes(-1), start, start.AddDays(31).AddMinutes(-1), start.AddDays(31) };
            for (var i = 0; i < times.Length; i++)
                db.Add(new WasteEntry
                {
                    BranchId = team.BranchId,
                    ProductId = team.Milk,
                    Quantity = i + 1,
                    Unit = Unit.Liter,
                    Reason = WasteReason.Spoiled,
                    RecordedById = userId,
                    RecordedAt = times[i],
                });
            await db.SaveChangesAsync();
        }

        Assert.Equal([3m, 2m], (await ListAsync(team.Owner, "2026-03-01", "2026-03-31")).Select(e => e.Quantity));
        Assert.Equal([2m], (await ListAsync(team.Owner, "2026-03-01", "2026-03-01")).Select(e => e.Quantity));
        foreach (var period in new[] { "from=2026-03-01&to=2026-04-01", "from=2026-03-02&to=2026-03-01" })
            Assert.Equal(HttpStatusCode.BadRequest, (await team.Owner.GetAsync($"/waste?{period}")).StatusCode);
    }

    [Fact]
    public async Task Roles_and_branches_are_enforced()
    {
        var team = await app.NewTeamAsync();
        var other = await app.NewTeamAsync();
        await RecordAsync(team.Staff, team.Milk);
        var id = Assert.Single(await ListAsync(team.Manager)).Id;

        Assert.Equal(HttpStatusCode.Forbidden, await RecordAsync(team.Owner, team.Milk));
        Assert.Equal(HttpStatusCode.Forbidden, (await team.Staff.GetAsync($"/waste?from={Today}&to={Today}")).StatusCode);
        foreach (var client in new[] { team.Owner, team.Staff })
            Assert.Equal(HttpStatusCode.Forbidden, (await client.DeleteAsync($"/waste/{id}")).StatusCode);

        Assert.Empty(await ListAsync(other.Manager));
        Assert.Equal(HttpStatusCode.NotFound, (await other.Manager.DeleteAsync($"/waste/{id}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, await RecordAsync(other.Staff, team.Milk));
        Assert.Single(await ListAsync(team.Manager));
    }

    [Fact]
    public async Task Quantity_and_reason_are_required()
    {
        var team = await app.NewTeamAsync();

        Assert.Equal(HttpStatusCode.BadRequest, await RecordAsync(team.Staff, team.Milk, 0));
        foreach (var body in new object[]
                 {
                     new { productId = team.Milk, reason = "Expired" },
                     new { productId = team.Milk, quantity = 1 },
                     new { productId = team.Milk, quantity = 1, reason = "Nonsense" },
                 })
            Assert.Equal(HttpStatusCode.BadRequest, (await team.Staff.PostAsJsonAsync("/waste", body)).StatusCode);
    }
}
