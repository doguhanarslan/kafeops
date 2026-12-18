using Core.Notifications;
using FirebaseAdmin;
using FirebaseAdmin.Messaging;
using Google.Apis.Auth.OAuth2;

namespace Api.Notifications;

public static class PushSetup
{
    /// <summary>
    /// Uses Firebase when 'Firebase:CredentialsPath' points to a service account key file.
    /// The key is a secret: keep it outside the repository.
    /// </summary>
    public static IServiceCollection AddPush(this IServiceCollection services, IConfiguration configuration)
    {
        services.AddScoped<PushNotifier>();
        var path = configuration["Firebase:CredentialsPath"];
        return string.IsNullOrWhiteSpace(path)
            ? services.AddSingleton<IPushSender, LoggingPushSender>()
            : services.AddSingleton<IPushSender>(p => new FcmPushSender(path, p.GetRequiredService<ILogger<FcmPushSender>>()));
    }
}

/// <summary>Stands in for Firebase when it is not configured.</summary>
public class LoggingPushSender(ILogger<LoggingPushSender> logger) : IPushSender
{
    public Task<IReadOnlyList<string>> SendAsync(IReadOnlyList<string> fids, PushMessage message, CancellationToken ct)
    {
        logger.LogWarning("Firebase is not configured. Push not sent to {Count} device(s): {Title}", fids.Count, message.Title);
        return Task.FromResult<IReadOnlyList<string>>([]);
    }
}

public class FcmPushSender(string credentialsPath, ILogger<FcmPushSender> logger) : IPushSender
{
    private readonly FirebaseMessaging _messaging = FirebaseMessaging.GetMessaging(FirebaseApp.Create(
        new AppOptions { Credential = CredentialFactory.FromFile<ServiceAccountCredential>(credentialsPath).ToGoogleCredential() },
        name: Guid.NewGuid().ToString()));

    public async Task<IReadOnlyList<string>> SendAsync(IReadOnlyList<string> fids, PushMessage message, CancellationToken ct)
    {
        var dead = new List<string>();
        foreach (var batch in fids.Chunk(500)) // Firebase's limit per call.
        {
            var result = await _messaging.SendEachForMulticastAsync(new MulticastMessage
            {
                Fids = batch,
                Notification = new Notification { Title = message.Title, Body = message.Body },
                Data = message.Data,
                Android = new AndroidConfig { Priority = Priority.High },
                Apns = new ApnsConfig { Aps = new Aps { Sound = "default" } },
            }, ct);

            var failures = result.Responses.Select((response, i) => (response.Exception, Fid: batch[i]))
                .Where(x => x.Exception is not null).ToLookup(x => x.Exception.MessagingErrorCode == MessagingErrorCode.Unregistered);
            dead.AddRange(failures[true].Select(x => x.Fid));
            if (failures[false].Any())
                logger.LogError(failures[false].First().Exception, "Firebase refused {Count} device(s).", failures[false].Count());
        }
        return dead;
    }
}
