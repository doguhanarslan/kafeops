using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using Api.Auth;
using Core.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Api.Tests;

public class AuthTests(TestApp app) : IClassFixture<TestApp>
{
    private const string Password = "correct-horse";
    private readonly HttpClient _client = app.CreateClient();

    private static string NewEmail() => $"{Guid.NewGuid():N}@example.com";

    private async Task<TokenResponse> RegisterAsync(string email)
    {
        var response = await _client.PostAsJsonAsync("/auth/register", new RegisterRequest(email, Password, "Test User"));
        response.EnsureSuccessStatusCode();
        return (await response.Content.ReadFromJsonAsync<TokenResponse>())!;
    }

    private Task<HttpResponseMessage> RefreshAsync(string token) =>
        _client.PostAsJsonAsync("/auth/refresh", new RefreshRequest(token));

    private Task<HttpResponseMessage> GetMeAsync(string? accessToken)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, "/me");
        if (accessToken is not null)
            request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return _client.SendAsync(request);
    }

    [Fact]
    public async Task Registered_user_can_read_own_profile()
    {
        var email = NewEmail();
        var tokens = await RegisterAsync(email);

        var response = await GetMeAsync(tokens.AccessToken);

        Assert.Equal(email, (await response.Content.ReadFromJsonAsync<MeResponse>())!.Email);
    }

    [Fact]
    public async Task Me_rejects_missing_and_tampered_tokens()
    {
        var parts = (await RegisterAsync(NewEmail())).AccessToken.Split('.');
        var otherParts = (await RegisterAsync(NewEmail())).AccessToken.Split('.');

        Assert.Equal(HttpStatusCode.Unauthorized, (await GetMeAsync(null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await GetMeAsync($"{parts[0]}.{otherParts[1]}.{parts[2]}")).StatusCode);
    }

    [Fact]
    public async Task Email_is_unique_ignoring_case()
    {
        var email = NewEmail();
        await RegisterAsync(email);

        var response = await _client.PostAsJsonAsync("/auth/register",
            new RegisterRequest(email.ToUpperInvariant(), Password, "Other"));

        Assert.Equal(HttpStatusCode.Conflict, response.StatusCode);
        Assert.Equal("email_taken", (await response.Content.ReadFromJsonAsync<ApiError>())!.Code);
    }

    [Theory]
    [InlineData("not-an-email", Password, "Name")]
    [InlineData("a@example.com", "short", "Name")]
    [InlineData("a@example.com", Password, " ")]
    [InlineData(null, null, null)]
    public async Task Register_rejects_invalid_input(string? email, string? password, string? fullName)
    {
        var response = await _client.PostAsJsonAsync("/auth/register", new { email, password, fullName });

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
    }

    [Fact]
    public async Task Login_accepts_correct_password_only()
    {
        var email = NewEmail();
        await RegisterAsync(email);

        var ok = await _client.PostAsJsonAsync("/auth/login", new LoginRequest(email, Password));
        var wrongPassword = await _client.PostAsJsonAsync("/auth/login", new LoginRequest(email, "wrong-password"));
        var unknownEmail = await _client.PostAsJsonAsync("/auth/login", new LoginRequest(NewEmail(), Password));

        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, wrongPassword.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, unknownEmail.StatusCode);
    }

    [Fact]
    public async Task Refresh_token_works_exactly_once()
    {
        var tokens = await RegisterAsync(NewEmail());

        var responses = await Task.WhenAll(Enumerable.Range(0, 5).Select(_ => RefreshAsync(tokens.RefreshToken)));

        var succeeded = Assert.Single(responses, r => r.StatusCode == HttpStatusCode.OK);
        Assert.Equal(4, responses.Count(r => r.StatusCode == HttpStatusCode.Unauthorized));
        var renewed = (await succeeded.Content.ReadFromJsonAsync<TokenResponse>())!;
        Assert.Equal(HttpStatusCode.OK, (await GetMeAsync(renewed.AccessToken)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await RefreshAsync(renewed.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task Expired_refresh_token_is_rejected()
    {
        var tokens = await RegisterAsync(NewEmail());
        var me = (await (await GetMeAsync(tokens.AccessToken)).Content.ReadFromJsonAsync<MeResponse>())!;
        using var scope = app.Services.CreateScope();
        await scope.ServiceProvider.GetRequiredService<AppDbContext>().RefreshTokens
            .Where(t => t.UserId == me.Id)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.ExpiresAt, DateTime.UtcNow.AddMinutes(-1)));

        Assert.Equal(HttpStatusCode.Unauthorized, (await RefreshAsync(tokens.RefreshToken)).StatusCode);
    }

    [Fact]
    public async Task Forgot_password_does_not_reveal_whether_email_exists()
    {
        var email = NewEmail();
        await RegisterAsync(email);

        var known = await _client.PostAsJsonAsync("/auth/forgot-password", new ForgotPasswordRequest(email));
        var unknown = await _client.PostAsJsonAsync("/auth/forgot-password", new ForgotPasswordRequest(NewEmail()));

        Assert.Equal(HttpStatusCode.Accepted, known.StatusCode);
        Assert.Equal(HttpStatusCode.Accepted, unknown.StatusCode);
    }
}
