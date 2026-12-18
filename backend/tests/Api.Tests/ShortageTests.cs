using System.Net;
using System.Net.Http.Json;
using Api.Catalog;
using Api.Shortages;
using Api.Tenancy;
using Core.Catalog;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Modules.Shortage;

namespace Api.Tests;

public class ShortageTests(TestApp app) : IClassFixture<TestApp>
{
    private sealed record Team(HttpClient Owner, HttpClient Manager, HttpClient Staff, List<ProductResponse> Products, Guid BranchId)
    {
        public Guid Milk => Products.Single(p => p.Name == "Süt").Id;
        public Guid Cups => Products.Single(p => p.Name == "Soğuk Bardak").Id;
    }

    private async Task<Team> NewTeamAsync()
    {
        var (owner, branch) = await app.NewOwnerAsync();
        var manager = await app.NewPendingAsync(branch, Role.Manager);
        await ApproveMemberAsync(owner);
        var staff = await app.NewPendingAsync(branch, Role.Staff);
        await ApproveMemberAsync(manager);
        var products = await (await staff.GetAsync("/products")).ReadAsync<List<ProductResponse>>();
        return new Team(owner, manager, staff, products, branch.BranchId);

        static async Task ApproveMemberAsync(HttpClient client)
        {
            var members = await (await client.GetAsync("/staff")).ReadAsync<List<StaffMemberResponse>>();
            var id = members.Single(m => m.Status == MembershipStatus.Pending).MembershipId;
            (await client.PostAsync($"/staff/{id}/approve", null)).EnsureSuccessStatusCode();
        }
    }

    private static Task<HttpResponseMessage> PostReportAsync(
        HttpClient client, Guid productId, ShortageLevel level = ShortageLevel.Low, decimal quantity = 1) =>
        client.PostAsJsonAsync("/shortages", new ReportShortageRequest(productId, level, quantity));

    private static async Task<ShortageResponse> ReportAsync(
        HttpClient client, Guid productId, ShortageLevel level = ShortageLevel.Low, decimal quantity = 1) =>
        await (await PostReportAsync(client, productId, level, quantity)).ReadAsync<ShortageResponse>();

    private static async Task<HttpStatusCode> ApproveAsync(HttpClient client, Guid id, decimal? quantity = null) =>
        (await client.PostAsJsonAsync($"/shortages/{id}/approve", new ApproveShortageRequest(quantity))).StatusCode;

    private static async Task<HttpStatusCode> ActAsync(HttpClient client, Guid id, string action) =>
        (await client.PostAsync($"/shortages/{id}/{action}", null)).StatusCode;

    private static async Task<int> OrderAsync(HttpClient client, params Guid[] ids) =>
        (await (await client.PostAsJsonAsync("/shortages/mark-ordered", new MarkOrderedRequest([.. ids])))
            .ReadAsync<MarkOrderedResponse>()).Count;

    private static async Task<List<ShortageResponse>> OpenAsync(HttpClient client) =>
        await (await client.GetAsync("/shortages")).ReadAsync<List<ShortageResponse>>();

    [Fact]
    public async Task Report_goes_from_reported_to_received()
    {
        var team = await NewTeamAsync();

        var report = await ReportAsync(team.Staff, team.Milk, quantity: 5);
        Assert.Equal((ShortageStatus.Reported, 5m, null), (report.Status, report.RequestedQty, report.ApprovedQty));
        Assert.Equal(0, await OrderAsync(team.Manager, report.Id)); // Not approved yet.

        Assert.Equal(HttpStatusCode.NoContent, await ApproveAsync(team.Manager, report.Id, 7.5m));
        var approved = Assert.Single(await OpenAsync(team.Staff));
        Assert.Equal((ShortageStatus.Approved, 5m, 7.5m), (approved.Status, approved.RequestedQty, approved.ApprovedQty));
        Assert.Equal(HttpStatusCode.Conflict, await ActAsync(team.Manager, report.Id, "receive")); // Not ordered yet.

        Assert.Equal(1, await OrderAsync(team.Manager, report.Id));
        Assert.Equal(HttpStatusCode.NoContent, await ActAsync(team.Manager, report.Id, "receive"));
        Assert.Empty(await OpenAsync(team.Staff));

        var history = await (await team.Owner.GetAsync("/shortages/history")).ReadAsync<List<ShortageResponse>>();
        Assert.Equal((report.Id, ShortageStatus.Received), (Assert.Single(history).Id, history[0].Status));
        var before = Uri.EscapeDataString(history[0].ClosedAt!.Value.ToString("O"));
        Assert.Empty(await (await team.Owner.GetAsync($"/shortages/history?before={before}")).ReadAsync<List<ShortageResponse>>());

        await ReportAsync(team.Staff, team.Milk); // Closed, so it can be reported again.
    }

    [Fact]
    public async Task Approving_without_a_quantity_keeps_the_requested_one()
    {
        var team = await NewTeamAsync();
        var report = await ReportAsync(team.Staff, team.Milk, quantity: 3);

        await ApproveAsync(team.Manager, report.Id);

        Assert.Equal(3m, Assert.Single(await OpenAsync(team.Staff)).ApprovedQty);
        Assert.Equal(HttpStatusCode.Conflict, await ApproveAsync(team.Manager, report.Id, 9));
        Assert.Equal(HttpStatusCode.Conflict, await ActAsync(team.Manager, report.Id, "reject"));
    }

    [Fact]
    public async Task Managers_own_report_is_approved_automatically()
    {
        var team = await NewTeamAsync();

        var report = await ReportAsync(team.Manager, team.Milk, quantity: 4);

        Assert.Equal((ShortageStatus.Approved, 4m), (report.Status, report.ApprovedQty));
    }

    [Fact]
    public async Task Simultaneous_reports_of_one_product_create_a_single_report()
    {
        var team = await NewTeamAsync();

        var responses = await Task.WhenAll(Enumerable.Range(0, 8).Select(_ => PostReportAsync(team.Staff, team.Milk)));

        var created = await Assert.Single(responses, r => r.StatusCode == HttpStatusCode.OK).ReadAsync<ShortageResponse>();
        foreach (var duplicate in responses.Where(r => r.StatusCode != HttpStatusCode.OK))
        {
            Assert.Equal(HttpStatusCode.Conflict, duplicate.StatusCode);
            var error = (await duplicate.Content.ReadFromJsonAsync<DuplicateShortageError>())!;
            Assert.Equal(("already_reported", created.Id, "Test User"), (error.Code, error.Report.Id, error.Report.ReportedBy));
        }
        Assert.Single(await OpenAsync(team.Staff));
    }

    [Fact]
    public async Task Out_upgrades_an_open_low_report_once()
    {
        var team = await NewTeamAsync();
        var low = await ReportAsync(team.Staff, team.Milk, ShortageLevel.Low, 5);

        var upgraded = await ReportAsync(team.Staff, team.Milk, ShortageLevel.Out);

        Assert.Equal((low.Id, ShortageLevel.Out, 5m), (upgraded.Id, upgraded.Level, upgraded.RequestedQty));
        Assert.Equal(HttpStatusCode.Conflict, (await PostReportAsync(team.Staff, team.Milk, ShortageLevel.Out)).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await PostReportAsync(team.Staff, team.Milk, ShortageLevel.Low)).StatusCode);
    }

    [Fact]
    public async Task Roles_are_enforced()
    {
        var team = await NewTeamAsync();
        var report = await ReportAsync(team.Staff, team.Milk);

        Assert.Equal(HttpStatusCode.Forbidden, (await PostReportAsync(team.Owner, team.Cups)).StatusCode);
        foreach (var client in new[] { team.Owner, team.Staff })
        {
            Assert.Equal(HttpStatusCode.Forbidden, await ApproveAsync(client, report.Id));
            Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(client, report.Id, "reject"));
            Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(client, report.Id, "receive"));
            Assert.Equal(HttpStatusCode.Forbidden,
                (await client.PostAsJsonAsync("/shortages/mark-ordered", new MarkOrderedRequest([report.Id]))).StatusCode);
        }
        foreach (var path in new[] { "order-list", "history", "summary?year=2026&month=1" })
            Assert.Equal(HttpStatusCode.Forbidden, (await team.Staff.GetAsync($"/shortages/{path}")).StatusCode);
        Assert.Single(await OpenAsync(team.Owner));
    }

    [Fact]
    public async Task Order_list_groups_approved_items_by_supplier()
    {
        var team = await NewTeamAsync();
        var supplier = await (await team.Manager.PostAsJsonAsync("/suppliers",
            new SupplierRequest("Sütçü", SupplierType.External, "05321234567"))).ReadAsync<SupplierResponse>();
        (await team.Manager.PutAsJsonAsync($"/products/{team.Milk}",
            new ProductRequest("Süt", "Soğuk İçecekler", Unit.Liter, supplier.Id))).EnsureSuccessStatusCode();
        var milk = await ReportAsync(team.Manager, team.Milk, quantity: 12);
        await ReportAsync(team.Manager, team.Cups, quantity: 2);
        await ReportAsync(team.Staff, team.Products.First(p => p.Id != team.Milk && p.Id != team.Cups).Id); // Not approved.

        var groups = await (await team.Manager.GetAsync("/shortages/order-list")).ReadAsync<List<OrderGroup>>();

        Assert.Equal(["Sütçü", null], groups.Select(g => g.SupplierName));
        Assert.Equal("905321234567", groups[0].WhatsAppPhone);
        Assert.Equal(new OrderItem(milk.Id, "Süt", Unit.Liter, 12, ShortageLevel.Low), Assert.Single(groups[0].Items));
        Assert.Equal("Soğuk Bardak", Assert.Single(groups[1].Items).ProductName);

        await OrderAsync(team.Manager, milk.Id);
        groups = await (await team.Manager.GetAsync("/shortages/order-list")).ReadAsync<List<OrderGroup>>();
        Assert.Null(Assert.Single(groups).SupplierName);
    }

    [Fact]
    public async Task Summary_counts_the_month_in_turkish_time_without_rejected_reports()
    {
        var team = await NewTeamAsync();
        using (var scope = app.Services.CreateScope())
        {
            scope.ServiceProvider.GetRequiredService<BranchContext>().BranchId = team.BranchId;
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var userId = await db.Memberships.Select(m => m.UserId).FirstAsync();
            // 1 March 00:00 in Turkey is 28 February 21:00 UTC.
            var marchStart = new DateTime(2025, 2, 28, 21, 0, 0, DateTimeKind.Utc);
            Add(team.Milk, marchStart.AddMinutes(-1), ShortageStatus.Received, 1, ShortageLevel.Low);
            Add(team.Milk, marchStart, ShortageStatus.Received, 10, ShortageLevel.Out);
            Add(team.Milk, marchStart.AddDays(5), ShortageStatus.Received, 20, ShortageLevel.Low);
            Add(team.Cups, marchStart.AddDays(6), ShortageStatus.Ordered, null, ShortageLevel.Low);
            Add(team.Cups, marchStart.AddDays(7), ShortageStatus.Rejected, 500, ShortageLevel.Out);
            await db.SaveChangesAsync();

            void Add(Guid productId, DateTime at, ShortageStatus status, int? hours, ShortageLevel level) => db.Add(new ShortageReport
            {
                BranchId = team.BranchId,
                ProductId = productId,
                Level = level,
                RequestedQty = 1,
                Status = status,
                ReportedById = userId,
                ReportedAt = at,
                ClosedAt = hours is null ? null : at.AddHours(hours.Value),
            });
        }

        var summary = await (await team.Owner.GetAsync("/shortages/summary?year=2025&month=3")).ReadAsync<SummaryResponse>();
        var empty = await (await team.Owner.GetAsync("/shortages/summary?year=2025&month=5")).ReadAsync<SummaryResponse>();

        Assert.Equal((3, 15d), (summary.ReportCount, summary.AverageHoursToClose));
        Assert.Equal(
            [new SummaryProduct(team.Milk, "Süt", 2, 1), new SummaryProduct(team.Cups, "Soğuk Bardak", 1, 0)], summary.TopProducts);
        Assert.Equal((0, null), (empty.ReportCount, empty.AverageHoursToClose));
        Assert.Equal(HttpStatusCode.BadRequest, (await team.Owner.GetAsync("/shortages/summary?year=2025&month=13")).StatusCode);
    }

    [Fact]
    public async Task Invalid_products_and_quantities_are_rejected()
    {
        var team = await NewTeamAsync();
        var other = await NewTeamAsync();
        var otherReport = await ReportAsync(other.Staff, other.Milk);
        (await team.Manager.PutAsJsonAsync($"/products/{team.Cups}",
            new ProductRequest("Soğuk Bardak", "Ambalaj & Sarf", Unit.Pack, null, IsActive: false))).EnsureSuccessStatusCode();

        Assert.Equal(HttpStatusCode.NotFound, (await PostReportAsync(team.Staff, other.Milk)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await PostReportAsync(team.Staff, team.Cups)).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await PostReportAsync(team.Staff, team.Milk, quantity: 0)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, await ApproveAsync(team.Manager, otherReport.Id));
        Assert.Equal(0, await OrderAsync(team.Manager, otherReport.Id));
        Assert.Empty(await OpenAsync(team.Staff));
    }

    [Fact]
    public async Task Quantity_defaults_to_one()
    {
        var team = await NewTeamAsync();

        var response = await team.Staff.PostAsJsonAsync("/shortages", new { productId = team.Milk, level = "Out" });

        Assert.Equal(1m, (await response.ReadAsync<ShortageResponse>()).RequestedQty);
    }
}
