using Kitaab.Domain.SharedKernel.Ids;
using Kitaab.Domain.SharedKernel.Text;
using Kitaab.Domain.SharedKernel.Time;

namespace Kitaab.UnitTests.TestVectors;

[VectorSuite(Suite)]
public sealed class UuidV5VectorTests
{
    private const string Suite = "ids.uuidv5";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () => new
        {
            uuid = UuidV5.Create(Guid.Parse(vector.Text("namespace")), vector.Text("name")).ToString("D"),
        });
    }
}

[VectorSuite(Suite)]
public sealed class DeterministicIdVectorTests
{
    private const string Suite = "ids.deterministic";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Guid IdOf(string property) => Guid.Parse(vector.Text(property));

        Vectors.Verify(vector, () =>
        {
            var id = vector.Text("kind") switch
            {
                "seededCategory" => DeterministicIds.SeededCategory(IdOf("bookId"), vector.Text("systemKey")),
                "tag" => DeterministicIds.Tag(IdOf("bookId"), vector.Text("name")),
                "keywordRule" => DeterministicIds.KeywordRule(IdOf("bookId"), vector.Text("keyword")),
                "occurrence" => DeterministicIds.Occurrence(IdOf("ruleId"), LocalDates.Parse(vector.Text("date"))),
                "userSettings" => DeterministicIds.UserSettings(IdOf("userId")),
                "notificationPreferences" => DeterministicIds.NotificationPreferences(IdOf("userId")),
                "budgetAlert" => DeterministicIds.BudgetAlert(
                    IdOf("budgetId"),
                    IdOf("userId"),
                    LocalDates.Parse(vector.Text("periodStart")),
                    vector.Int32Of("threshold")),
                var kind => throw new InvalidOperationException("Unknown kind " + kind),
            };
            return new { name = id.Name, uuid = id.Id.ToString("D") };
        });
    }
}

[VectorSuite(Suite)]
public sealed class TextNormalizeVectorTests
{
    private const string Suite = "text.normalize";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () => new
        {
            text = vector.Text("kind") == "tag"
                ? TextNormalizer.NormalizeTag(vector.Text("text"))
                : TextNormalizer.Normalize(vector.Text("text")),
        });
    }
}
