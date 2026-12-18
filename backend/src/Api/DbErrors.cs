using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace Api;

public static class DbErrors
{
    public static bool IsUniqueViolation(this DbUpdateException e) =>
        e.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation };
}
