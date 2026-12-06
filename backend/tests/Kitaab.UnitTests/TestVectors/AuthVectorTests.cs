using Kitaab.Domain.Identity;

namespace Kitaab.UnitTests.TestVectors;

[VectorSuite(Suite)]
public sealed class PasswordPolicyVectorTests
{
    private const string Suite = "auth.password_policy";

    public static TheoryData<string> Cases => Vectors.CaseNames(Suite);

    [Theory]
    [MemberData(nameof(Cases))]
    public void Case(string name)
    {
        var vector = Vectors.Get(Suite, name);
        Vectors.Verify(vector, () => new
        {
            normalizedLength = PasswordPolicy.CodePointLength(PasswordPolicy.Validate(vector.Text("password"))),
        });
    }
}
