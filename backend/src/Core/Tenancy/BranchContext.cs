namespace Core.Tenancy;

/// <summary>Marks an entity as belonging to one branch. <see cref="Data.AppDbContext"/> filters and guards it.</summary>
public interface IBranchScoped
{
    Guid BranchId { get; }
}

/// <summary>
/// The branch the current request acts on. Set only after access has been checked.
/// While it is null, branch-scoped queries return nothing and branch-scoped writes throw.
/// </summary>
public class BranchContext
{
    public Guid? BranchId { get; set; }

    /// <summary>The caller's role in <see cref="BranchId"/>.</summary>
    public Role? Role { get; set; }
}
