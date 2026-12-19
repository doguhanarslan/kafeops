using System.Net;
using Api.Attendance;
using Api.Tenancy;
using Core.Tenancy;

namespace Api.Tests;

public class AttendanceTests(TestApp app) : IClassFixture<TestApp>
{
    private const string Day = "2026-03-02";

    private static async Task<List<AttendanceResponse>> ListAsync(HttpClient client, string date = Day) =>
        await (await client.GetAsync($"/attendance/{date}")).ReadAsync<List<AttendanceResponse>>();

    private static async Task<HttpStatusCode> MarkAsync(HttpClient client, Guid id, string date = Day) =>
        (await client.PutAsync($"/attendance/{date}/{id}", null)).StatusCode;

    private static async Task<HttpStatusCode> UnmarkAsync(HttpClient client, Guid id) =>
        (await client.DeleteAsync($"/attendance/{Day}/{id}")).StatusCode;

    private static async Task<Guid> StaffIdAsync(Team team) =>
        (await ListAsync(team.Manager)).Single(m => m.Role == Role.Staff).MembershipId;

    [Fact]
    public async Task Manager_marks_who_worked_on_a_day()
    {
        var team = await app.NewTeamAsync();
        Assert.Equal([Role.Manager, Role.Staff], (await ListAsync(team.Owner)).Select(m => m.Role).Order().Reverse());
        var id = await StaffIdAsync(team);

        var results = await Task.WhenAll(Enumerable.Range(0, 5).Select(_ => MarkAsync(team.Manager, id)));

        Assert.All(results, status => Assert.Equal(HttpStatusCode.NoContent, status)); // Marking twice is harmless.
        Assert.Equal(id, Assert.Single(await ListAsync(team.Owner), m => m.Worked).MembershipId);
        Assert.DoesNotContain(await ListAsync(team.Manager, "2026-03-03"), m => m.Worked);

        Assert.Equal(HttpStatusCode.NoContent, await UnmarkAsync(team.Manager, id));
        Assert.DoesNotContain(await ListAsync(team.Manager), m => m.Worked);
    }

    [Fact]
    public async Task People_who_left_stay_on_the_days_they_worked()
    {
        var team = await app.NewTeamAsync();
        var id = await StaffIdAsync(team);
        await MarkAsync(team.Manager, id);
        (await team.Manager.PostAsync($"/staff/{id}/remove", null)).EnsureSuccessStatusCode();

        Assert.Contains(await ListAsync(team.Manager), m => m.MembershipId == id);
        Assert.DoesNotContain(await ListAsync(team.Manager, "2026-03-03"), m => m.MembershipId == id);
        Assert.Equal(HttpStatusCode.NotFound, await MarkAsync(team.Manager, id, "2026-03-03"));
    }

    [Fact]
    public async Task Period_lists_the_days_each_person_worked()
    {
        var team = await app.NewTeamAsync();
        var id = await StaffIdAsync(team);
        foreach (var date in new[] { "2026-02-28", "2026-03-31", "2026-03-01", "2026-04-01" })
            await MarkAsync(team.Manager, id, date);

        var people = await (await team.Owner.GetAsync("/attendance?from=2026-03-01&to=2026-03-31"))
            .ReadAsync<List<AttendancePeriodResponse>>();

        Assert.Equal(2, people.Count);
        Assert.Equal([new DateOnly(2026, 3, 1), new DateOnly(2026, 3, 31)], people.Single(p => p.MembershipId == id).Days);
        Assert.Empty(people.Single(p => p.MembershipId != id).Days);
        Assert.Equal(HttpStatusCode.Forbidden, (await team.Staff.GetAsync("/attendance?from=2026-03-01&to=2026-03-31")).StatusCode);
        foreach (var period in new[] { "from=2026-03-01&to=2026-04-01", "from=2026-03-02&to=2026-03-01" })
            Assert.Equal(HttpStatusCode.BadRequest, (await team.Owner.GetAsync($"/attendance?{period}")).StatusCode);
    }

    [Fact]
    public async Task Only_the_branch_manager_can_mark_and_never_in_the_future()
    {
        var team = await app.NewTeamAsync();
        var other = await app.NewTeamAsync();
        var id = await StaffIdAsync(team);

        Assert.Equal(HttpStatusCode.Forbidden, await MarkAsync(team.Owner, id));
        Assert.Equal(HttpStatusCode.Forbidden, await MarkAsync(team.Staff, id));
        Assert.Equal(HttpStatusCode.Forbidden, (await team.Staff.GetAsync($"/attendance/{Day}")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, await MarkAsync(other.Manager, id));
        await MarkAsync(team.Manager, id);
        await UnmarkAsync(other.Manager, id);
        Assert.Contains(await ListAsync(team.Manager), m => m.Worked);

        var future = DateTime.UtcNow.AddDays(2).ToString("yyyy-MM-dd");
        Assert.Equal(HttpStatusCode.BadRequest, await MarkAsync(team.Manager, id, future));
    }
}
