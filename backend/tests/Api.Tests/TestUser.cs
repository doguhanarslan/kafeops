using System.Net.Http.Headers;
using System.Net.Http.Json;
using Api.Auth;
using Api.Tenancy;
using Core.Tenancy;

namespace Api.Tests;

public static class TestUser
{
    /// <summary>A client logged in as a brand new user.</summary>
    public static async Task<HttpClient> NewUserAsync(this TestApp app)
    {
        var client = app.CreateClient();
        var response = await client.PostAsJsonAsync("/auth/register",
            new RegisterRequest($"{Guid.NewGuid():N}@example.com", "correct-horse", "Test User"));
        var tokens = await response.ReadAsync<TokenResponse>();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", tokens.AccessToken);
        return client;
    }

    /// <summary>A new owner with a new branch, already selected as the active branch.</summary>
    public static async Task<(HttpClient Client, CreateOrganizationResponse Branch)> NewOwnerAsync(this TestApp app)
    {
        var client = await app.NewUserAsync();
        var response = await client.PostAsJsonAsync("/organizations", new CreateOrganizationRequest("Org", "Branch"));
        var branch = await response.ReadAsync<CreateOrganizationResponse>();
        client.UseBranch(branch.BranchId);
        return (client, branch);
    }

    /// <summary>A new user who has asked to join and is waiting for approval.</summary>
    public static async Task<HttpClient> NewPendingAsync(this TestApp app, CreateOrganizationResponse branch, Role role)
    {
        var client = await app.NewUserAsync();
        (await client.PostAsJsonAsync("/memberships/join", new JoinRequest(branch.JoinCode, role))).EnsureSuccessStatusCode();
        client.UseBranch(branch.BranchId);
        return client;
    }

    public static void UseBranch(this HttpClient client, Guid branchId)
    {
        client.DefaultRequestHeaders.Remove(BranchAccess.Header);
        client.DefaultRequestHeaders.Add(BranchAccess.Header, branchId.ToString());
    }

    public static async Task<T> ReadAsync<T>(this HttpResponseMessage response)
    {
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<T>())!;
    }
}
