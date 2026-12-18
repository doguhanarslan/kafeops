using Api.Catalog;
using Api.Tenancy;
using Core.Tenancy;

namespace Api.Tests;

/// <summary>A new branch with one active member of each role.</summary>
public sealed record Team(HttpClient Owner, HttpClient Manager, HttpClient Staff, List<ProductResponse> Products, Guid BranchId)
{
    public Guid Milk => Products.Single(p => p.Name == "Süt").Id;
    public Guid Cups => Products.Single(p => p.Name == "Soğuk Bardak").Id;
}

public static class TestTeam
{
    public static async Task<Team> NewTeamAsync(this TestApp app)
    {
        var (owner, branch) = await app.NewOwnerAsync();
        var manager = await app.NewPendingAsync(branch, Role.Manager);
        await ApproveMemberAsync(owner);
        var staff = await app.NewPendingAsync(branch, Role.Staff);
        await ApproveMemberAsync(manager);
        var products = await (await staff.GetAsync("/products")).ReadAsync<List<ProductResponse>>();
        return new Team(owner, manager, staff, products, branch.BranchId);
    }

    private static async Task ApproveMemberAsync(HttpClient client)
    {
        var members = await (await client.GetAsync("/staff")).ReadAsync<List<StaffMemberResponse>>();
        var id = members.Single(m => m.Status == MembershipStatus.Pending).MembershipId;
        (await client.PostAsync($"/staff/{id}/approve", null)).EnsureSuccessStatusCode();
    }
}
