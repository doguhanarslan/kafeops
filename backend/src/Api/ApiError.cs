namespace Api;

/// <summary>Error body for expected failures. The app maps <paramref name="Code"/> to Turkish text.</summary>
public sealed record ApiError(string Code);
