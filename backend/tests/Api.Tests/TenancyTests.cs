using System.Net;
using System.Net.Http.Json;
using Api.Tenancy;
using Core.Data;
using Core.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Api.Tests;

public class TenancyTests(TestApp app) : IClassFixture<TestApp>
{
    private static async Task AssertErrorAsync(HttpStatusCode status, string code, HttpResponseMessage response)
    {
        Assert.Equal(status, response.StatusCode);
        Assert.Equal(code, (await response.Content.ReadFromJsonAsync<ApiError>())!.Code);
    }

    [Fact]
    public async Task Creating_an_organization_makes_the_user_its_active_owner()
    {
        var (owner, branch) = await app.NewOwnerAsync();

        var memberships = await (await owner.GetAsync("/memberships")).ReadAsync<List<MembershipResponse>>();
        var code = await (await owner.GetAsync("/branch/join-code")).ReadAsync<JoinCodeResponse>();

        Assert.Equal(new MembershipResponse(branch.BranchId, "Org", "Branch", Role.Owner, MembershipStatus.Active), Assert.Single(memberships));
        Assert.Equal(branch.JoinCode, code.JoinCode);
    }

    [Fact]
    public async Task Joining_is_pending_and_gives_no_branch_access()
    {
        var (_, branch) = await app.NewOwnerAsync();
        var manager = await app.NewPendingAsync(branch, Role.Manager);

        var memberships = await (await manager.GetAsync("/memberships")).ReadAsync<List<MembershipResponse>>();

        Assert.Equal(MembershipStatus.Pending, Assert.Single(memberships).Status);
        await AssertErrorAsync(HttpStatusCode.Forbidden, "no_branch_access", await manager.GetAsync("/branch/join-code"));
    }

    [Fact]
    public async Task Join_code_is_case_insensitive_and_cannot_be_used_twice_by_the_same_user()
    {
        var (_, branch) = await app.NewOwnerAsync();
        var user = await app.NewUserAsync();
        var request = new JoinRequest($" {branch.JoinCode.ToLowerInvariant()} ", Role.Staff);

        var responses = await Task.WhenAll(
            user.PostAsJsonAsync("/memberships/join", request), user.PostAsJsonAsync("/memberships/join", request));

        Assert.Single(responses, r => r.StatusCode == HttpStatusCode.OK);
        await AssertErrorAsync(HttpStatusCode.Conflict, "already_member", responses.Single(r => r.StatusCode != HttpStatusCode.OK));
    }

    [Fact]
    public async Task Join_rejects_owner_role_missing_role_and_unknown_code()
    {
        var (_, branch) = await app.NewOwnerAsync();
        var user = await app.NewUserAsync();

        await AssertErrorAsync(HttpStatusCode.BadRequest, "role_not_allowed",
            await user.PostAsJsonAsync("/memberships/join", new JoinRequest(branch.JoinCode, Role.Owner)));
        Assert.Equal(HttpStatusCode.BadRequest,
            (await user.PostAsJsonAsync("/memberships/join", new { branch.JoinCode })).StatusCode);
        await AssertErrorAsync(HttpStatusCode.NotFound, "invalid_join_code",
            await user.PostAsJsonAsync("/memberships/join", new JoinRequest("00000000", Role.Staff)));
    }

    [Fact]
    public async Task Regenerating_the_join_code_invalidates_the_old_one()
    {
        var (owner, branch) = await app.NewOwnerAsync();
        var renewed = await (await owner.PostAsync("/branch/join-code/regenerate", null)).ReadAsync<JoinCodeResponse>();
        var user = await app.NewUserAsync();

        await AssertErrorAsync(HttpStatusCode.NotFound, "invalid_join_code",
            await user.PostAsJsonAsync("/memberships/join", new JoinRequest(branch.JoinCode, Role.Staff)));
        Assert.Equal(HttpStatusCode.OK,
            (await user.PostAsJsonAsync("/memberships/join", new JoinRequest(renewed.JoinCode, Role.Staff))).StatusCode);
    }

    [Fact]
    public async Task Owner_cannot_act_on_another_branch()
    {
        var (owner, _) = await app.NewOwnerAsync();
        var (_, otherBranch) = await app.NewOwnerAsync();

        owner.UseBranch(otherBranch.BranchId);
        await AssertErrorAsync(HttpStatusCode.Forbidden, "no_branch_access", await owner.GetAsync("/branch/join-code"));

        owner.DefaultRequestHeaders.Remove(BranchAccess.Header);
        await AssertErrorAsync(HttpStatusCode.BadRequest, "branch_required", await owner.GetAsync("/branch/join-code"));
    }

    [Fact]
    public async Task Database_context_isolates_branches()
    {
        var (_, first) = await app.NewOwnerAsync();
        var (_, second) = await app.NewOwnerAsync();
        using var scope = app.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var current = scope.ServiceProvider.GetRequiredService<BranchContext>();

        Assert.Empty(await db.Memberships.ToListAsync());

        current.BranchId = first.BranchId;
        var membership = Assert.Single(await db.Memberships.ToListAsync());
        Assert.Equal(first.BranchId, membership.BranchId);

        current.BranchId = second.BranchId;
        membership.Role = Role.Staff;
        await Assert.ThrowsAsync<InvalidOperationException>(() => db.SaveChangesAsync());
    }
}
