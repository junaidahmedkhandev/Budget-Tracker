using Kitaab.IntegrationTests.TestServices;

// One PostgreSQL and one SeaweedFS container for the whole test run, started only when a test asks
// for them.
[assembly: AssemblyFixture(typeof(PostgresServer))]
[assembly: AssemblyFixture(typeof(ObjectStorageServer))]
[assembly: AssemblyFixture(typeof(MailServer))]
