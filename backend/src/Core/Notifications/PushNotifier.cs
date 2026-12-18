using Core.Data;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace Core.Notifications;

/// <param name="Data">Read by the app to open the right screen when the notification is tapped.</param>
public sealed record PushMessage(string Title, string Body, IReadOnlyDictionary<string, string> Data);

public interface IPushSender
{
    /// <summary>Returns the Firebase Installation IDs that no longer exist and should be forgotten.</summary>
    Task<IReadOnlyList<string>> SendAsync(IReadOnlyList<string> fids, PushMessage message, CancellationToken ct);
}

public class PushNotifier(AppDbContext db, IPushSender sender, ILogger<PushNotifier> logger)
{
    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(5);

    /// <summary>
    /// Best effort: the action being announced is already saved, so a push failure is logged and never thrown.
    /// Does not take the request's token, because the push must go out even if the caller disconnects.
    /// </summary>
    public async Task NotifyAsync(IReadOnlyCollection<Guid> userIds, PushMessage message)
    {
        try
        {
            using var timeout = new CancellationTokenSource(Timeout);
            var ids = userIds.ToList();
            var fids = await db.Devices.Where(d => ids.Contains(d.UserId)).Select(d => d.Fid).ToListAsync(timeout.Token);
            if (fids.Count == 0)
                return;

            var dead = (await sender.SendAsync(fids, message, timeout.Token)).ToList();
            if (dead.Count > 0)
                await db.Devices.Where(d => dead.Contains(d.Fid)).ExecuteDeleteAsync(timeout.Token);
        }
        catch (Exception e)
        {
            logger.LogError(e, "Push notification could not be sent.");
        }
    }
}
