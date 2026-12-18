using System.Reflection;
using Microsoft.EntityFrameworkCore;

namespace Core.Data;

/// <summary>Registered by each module so its EF configurations are picked up by <see cref="AppDbContext"/>.</summary>
public sealed record ModelAssembly(Assembly Assembly);

public class AppDbContext(DbContextOptions<AppDbContext> options, IEnumerable<ModelAssembly> modelAssemblies)
    : DbContext(options)
{
    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        foreach (var model in modelAssemblies)
            modelBuilder.ApplyConfigurationsFromAssembly(model.Assembly);
    }
}
