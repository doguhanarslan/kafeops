using System.Net;
using System.Net.Http.Json;
using Api.Tenancy;
using Core.Tenancy;

namespace Api.Tests;

public class StaffTests(TestApp app) : IClassFixture<TestApp>
{
    private static async Task<List<StaffMemberResponse>> ListAsync(HttpClient client) =>
        await (await client.GetAsync("/staff")).ReadAsync<List<StaffMemberResponse>>();

    private static async Task<HttpStatusCode> ActAsync(HttpClient client, Guid membershipId, string action) =>
        (await client.PostAsync($"/staff/{membershipId}/{action}", null)).StatusCode;

    private static async Task<Guid> PendingIdAsync(HttpClient client, Role role) =>
        (await ListAsync(client)).Single(m => m.Role == role && m.Status == MembershipStatus.Pending).MembershipId;

    private async Task<(HttpClient Owner, HttpClient Manager, CreateOrganizationResponse Branch)> NewBranchWithManagerAsync()
    {
        var (owner, branch) = await app.NewOwnerAsync();
        var manager = await app.NewPendingAsync(branch, Role.Manager);
        Assert.Equal(HttpStatusCode.NoContent, await ActAsync(owner, await PendingIdAsync(owner, Role.Manager), "approve"));
        return (owner, manager, branch);
    }

    [Fact]
    public async Task Manager_approves_staff_and_removal_takes_effect_immediately()
    {
        var (_, manager, branch) = await NewBranchWithManagerAsync();
        var staff = await app.NewPendingAsync(branch, Role.Staff);
        var id = await PendingIdAsync(manager, Role.Staff);

        Assert.Equal("no_branch_access", await ErrorAsync(staff));
        Assert.Equal(HttpStatusCode.NoContent, await ActAsync(manager, id, "approve"));
        Assert.Equal("role_not_allowed", await ErrorAsync(staff)); // In the branch now, but /staff is not for staff.
        Assert.Equal(HttpStatusCode.NoContent, await ActAsync(manager, id, "remove"));
        Assert.Equal("no_branch_access", await ErrorAsync(staff)); // Same, still unexpired access token.
        Assert.DoesNotContain(await ListAsync(manager), m => m.MembershipId == id);

        static async Task<string> ErrorAsync(HttpClient client)
        {
            var response = await client.GetAsync("/staff");
            Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
            return System.Text.Json.JsonDocument.Parse(await response.Content.ReadAsStringAsync())
                .RootElement.GetProperty("code").GetString()!;
        }
    }

    [Fact]
    public async Task Roles_can_only_decide_on_the_role_below_them()
    {
        var (owner, manager, branch) = await NewBranchWithManagerAsync();
        await app.NewPendingAsync(branch, Role.Staff);
        await app.NewPendingAsync(branch, Role.Manager);
        var ownerId = (await ListAsync(manager)).Single(m => m.Role == Role.Owner).MembershipId;

        Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(owner, await PendingIdAsync(owner, Role.Staff), "approve"));
        Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(manager, await PendingIdAsync(manager, Role.Manager), "approve"));
        Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(manager, ownerId, "remove"));
        Assert.Equal(HttpStatusCode.Forbidden, await ActAsync(owner, ownerId, "remove"));
    }

    [Fact]
    public async Task Employment_type_is_set_by_the_role_above()
    {
        var team = await app.NewTeamAsync();
        var members = await ListAsync(team.Manager);
        var staffId = members.Single(m => m.Role == Role.Staff).MembershipId;
        Assert.All(members, m => Assert.Equal(EmploymentType.FullTime, m.EmploymentType));

        Assert.Equal(HttpStatusCode.NoContent, await SetAsync(team.Manager));
        Assert.Equal(HttpStatusCode.Forbidden, await SetAsync(team.Owner));
        Assert.Equal(HttpStatusCode.Forbidden, await SetAsync(team.Staff));

        Assert.Equal(EmploymentType.PartTime, (await ListAsync(team.Owner)).Single(m => m.MembershipId == staffId).EmploymentType);

        async Task<HttpStatusCode> SetAsync(HttpClient client) =>
            (await client.PutAsJsonAsync($"/staff/{staffId}/employment-type", new EmploymentTypeRequest(EmploymentType.PartTime))).StatusCode;
    }

    [Fact]
    public async Task Rejected_user_can_ask_again_and_needs_approval_again()
    {
        var (_, manager, branch) = await NewBranchWithManagerAsync();
        var staff = await app.NewPendingAsync(branch, Role.Staff);
        var id = await PendingIdAsync(manager, Role.Staff);

        Assert.Equal(HttpStatusCode.NoContent, await ActAsync(manager, id, "reject"));
        Assert.Equal(HttpStatusCode.Conflict, await ActAsync(manager, id, "approve"));
        (await staff.PostAsJsonAsync("/memberships/join", new JoinRequest(branch.JoinCode, Role.Staff))).EnsureSuccessStatusCode();

        Assert.Equal(id, await PendingIdAsync(manager, Role.Staff));
    }

    [Fact]
    public async Task Members_of_other_branches_are_invisible()
    {
        var (_, manager, _) = await NewBranchWithManagerAsync();
        var (_, otherManager, otherBranch) = await NewBranchWithManagerAsync();
        await app.NewPendingAsync(otherBranch, Role.Staff);
        var otherStaffId = await PendingIdAsync(otherManager, Role.Staff);

        Assert.DoesNotContain(await ListAsync(manager), m => m.MembershipId == otherStaffId);
        Assert.Equal(HttpStatusCode.NotFound, await ActAsync(manager, otherStaffId, "approve"));
    }
}
