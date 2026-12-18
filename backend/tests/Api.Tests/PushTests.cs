using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using Api.Notifications;
using Api.Shortages;
using Api.Tenancy;
using Core.Notifications;
using Core.Tenancy;
using Modules.Shortage;

namespace Api.Tests;

/// <summary>Records pushes instead of sending them. IDs starting with "dead" or "broken" simulate failures.</summary>
public class FakePushSender : IPushSender
{
    private readonly ConcurrentQueue<(string Fid, PushMessage Message)> _sent = new();

    public Task<IReadOnlyList<string>> SendAsync(IReadOnlyList<string> fids, PushMessage message, CancellationToken ct)
    {
        if (fids.Any(t => t.StartsWith("broken")))
            throw new InvalidOperationException("Simulated Firebase outage.");
        foreach (var fid in fids)
            _sent.Enqueue((fid, message));
        return Task.FromResult<IReadOnlyList<string>>(fids.Where(t => t.StartsWith("dead")).ToList());
    }

    public List<PushMessage> To(string fid) => _sent.Where(s => s.Fid == fid).Select(s => s.Message).ToList();
}

public class PushTests(TestApp app) : IClassFixture<TestApp>
{
    private static async Task<string> AddPhoneAsync(HttpClient client, string prefix = "phone")
    {
        var fid = $"{prefix}-{Guid.NewGuid()}";
        (await client.PostAsJsonAsync("/devices", new DeviceRequest(fid))).EnsureSuccessStatusCode();
        return fid;
    }

    private static Task<HttpResponseMessage> PostReportAsync(HttpClient client, Guid productId, ShortageLevel level) =>
        client.PostAsJsonAsync("/shortages", new ReportShortageRequest(productId, level, 2.5m));

    private static async Task<Guid> ReportAsync(HttpClient client, Guid productId, ShortageLevel level) =>
        (await (await PostReportAsync(client, productId, level)).ReadAsync<ShortageResponse>()).Id;

    [Fact]
    public async Task Out_report_notifies_only_the_managers_of_that_branch()
    {
        var team = await app.NewTeamAsync();
        var other = await app.NewTeamAsync();
        var manager = await AddPhoneAsync(team.Manager);
        string[] silent = [await AddPhoneAsync(team.Owner), await AddPhoneAsync(team.Staff), await AddPhoneAsync(other.Manager)];

        var id = await ReportAsync(team.Staff, team.Milk, ShortageLevel.Out);

        var message = Assert.Single(app.Push.To(manager));
        Assert.Equal(("Bitti: Süt", "Test User bildirdi · 2,5 L"), (message.Title, message.Body));
        Assert.Equal(("shortage_out", id.ToString(), team.BranchId.ToString()),
            (message.Data["type"], message.Data["reportId"], message.Data["branchId"]));
        Assert.All(silent, fid => Assert.Empty(app.Push.To(fid)));
    }

    [Fact]
    public async Task Low_report_is_silent_until_it_is_upgraded_to_out()
    {
        var team = await app.NewTeamAsync();
        var manager = await AddPhoneAsync(team.Manager);

        await ReportAsync(team.Staff, team.Milk, ShortageLevel.Low);
        Assert.Empty(app.Push.To(manager));

        await ReportAsync(team.Staff, team.Milk, ShortageLevel.Out);
        Assert.Single(app.Push.To(manager));

        await PostReportAsync(team.Staff, team.Milk, ShortageLevel.Out); // Duplicate.
        Assert.Single(app.Push.To(manager));
    }

    [Fact]
    public async Task Managers_are_not_notified_about_their_own_report()
    {
        var team = await app.NewTeamAsync();
        var manager = await AddPhoneAsync(team.Manager);

        await ReportAsync(team.Manager, team.Milk, ShortageLevel.Out);

        Assert.Empty(app.Push.To(manager));
    }

    [Fact]
    public async Task Reporter_hears_about_approval_and_rejection()
    {
        var team = await app.NewTeamAsync();
        var staff = await AddPhoneAsync(team.Staff);
        var milk = await ReportAsync(team.Staff, team.Milk, ShortageLevel.Low);
        var cups = await ReportAsync(team.Staff, team.Cups, ShortageLevel.Low);

        await team.Manager.PostAsJsonAsync($"/shortages/{milk}/approve", new ApproveShortageRequest(null));
        await team.Manager.PostAsync($"/shortages/{milk}/reject", null); // Already approved, so nothing to announce.
        await team.Manager.PostAsync($"/shortages/{cups}/reject", null);

        Assert.Equal(["Onaylandı: Süt", "Reddedildi: Soğuk Bardak"], app.Push.To(staff).Select(m => m.Title));
    }

    [Fact]
    public async Task Removed_member_is_not_notified()
    {
        var team = await app.NewTeamAsync();
        var staff = await AddPhoneAsync(team.Staff);
        var report = await ReportAsync(team.Staff, team.Milk, ShortageLevel.Low);
        var members = await (await team.Manager.GetAsync("/staff")).ReadAsync<List<StaffMemberResponse>>();
        var staffId = members.Single(m => m.Role == Role.Staff).MembershipId;
        (await team.Manager.PostAsync($"/staff/{staffId}/remove", null)).EnsureSuccessStatusCode();

        await team.Manager.PostAsJsonAsync($"/shortages/{report}/approve", new ApproveShortageRequest(null));

        Assert.Empty(app.Push.To(staff));
    }

    [Fact]
    public async Task Phone_follows_the_last_login_and_stops_after_logout()
    {
        var team = await app.NewTeamAsync();
        var shared = await AddPhoneAsync(team.Staff);
        (await team.Manager.PostAsJsonAsync("/devices", new DeviceRequest(shared))).EnsureSuccessStatusCode();
        await team.Staff.PostAsJsonAsync("/devices/unregister", new DeviceRequest(shared)); // No longer theirs.

        await ReportAsync(team.Staff, team.Milk, ShortageLevel.Out);
        Assert.Single(app.Push.To(shared));

        await team.Manager.PostAsJsonAsync("/devices/unregister", new DeviceRequest(shared));
        await ReportAsync(team.Staff, team.Cups, ShortageLevel.Out);
        Assert.Single(app.Push.To(shared));
    }

    [Fact]
    public async Task Dead_installations_are_forgotten_and_outages_do_not_fail_the_report()
    {
        var team = await app.NewTeamAsync();
        var dead = await AddPhoneAsync(team.Manager, "dead");
        await ReportAsync(team.Staff, team.Milk, ShortageLevel.Out);
        await ReportAsync(team.Staff, team.Products.First(p => p.Id != team.Milk && p.Id != team.Cups).Id, ShortageLevel.Out);
        Assert.Single(app.Push.To(dead)); // The second push no longer tried it.
        await AddPhoneAsync(team.Manager, "broken");

        var response = await PostReportAsync(team.Staff, team.Cups, ShortageLevel.Out);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }
}
