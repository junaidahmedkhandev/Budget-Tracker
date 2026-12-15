# The API image (PLAN §4.4, §16.2). Build it from the repository root, because the domain embeds
# contracts/reference/currencies.json:
#
#   docker build -f backend/Dockerfile -t kitaab-api:local .
#
# Targets:
#   api         (default) the API on the chiseled "-extra" runtime, which includes ICU for NFKC
#   migrations  the EF Core migration bundle; run it with --connection "<connection string>"
#
# Base images are pinned by digest; Dependabot updates the tag and the digest together.

FROM mcr.microsoft.com/dotnet/sdk:10.0.405-noble@sha256:8e275ae10c1e25bad09a33afd15ae38a96fb8c7b7183b3a158a35d58e4dd46da AS build
WORKDIR /src

# Restore first, so this layer is reused until a project or package file changes.
COPY .editorconfig ./
COPY backend/global.json backend/nuget.config backend/dotnet-tools.json backend/Directory.Build.props backend/Directory.Packages.props backend/
COPY backend/src/Kitaab.Domain/Kitaab.Domain.csproj backend/src/Kitaab.Domain/
COPY backend/src/Kitaab.Application/Kitaab.Application.csproj backend/src/Kitaab.Application/
COPY backend/src/Kitaab.Infrastructure/Kitaab.Infrastructure.csproj backend/src/Kitaab.Infrastructure/
COPY backend/src/Kitaab.Api/Kitaab.Api.csproj backend/src/Kitaab.Api/
WORKDIR /src/backend
RUN dotnet restore src/Kitaab.Api/Kitaab.Api.csproj \
 && dotnet tool restore

COPY contracts/reference/ /src/contracts/reference/
COPY backend/src/ src/
RUN dotnet publish src/Kitaab.Api/Kitaab.Api.csproj --configuration Release --no-restore --output /out/api -p:UseAppHost=false

FROM build AS bundle
# Self-contained, so the bundle doesn't depend on where the runtime image keeps .NET. A build for a
# runtime needs a restore for that runtime first (otherwise NETSDK1047). --verbose stays: without it a
# failure only says "Build failed. Use --verbose to see errors" (CI round 4 on PR #8). Building a bundle
# needs no connection string or secret, so the log holds none.
ARG TARGETARCH
RUN case "$TARGETARCH" in arm64) rid=linux-arm64 ;; *) rid=linux-x64 ;; esac \
 && dotnet restore src/Kitaab.Api/Kitaab.Api.csproj --runtime "$rid" \
 && dotnet ef migrations bundle \
      --project src/Kitaab.Infrastructure --startup-project src/Kitaab.Api \
      --configuration Release --runtime "$rid" --self-contained --output /out/efbundle --verbose

FROM mcr.microsoft.com/dotnet/aspnet:10.0.16-noble-chiseled-extra@sha256:d423e62cc92855b5bfcd0ddde7d03d11731d5e689ec82f7e93a1756302a400a8 AS runtime
# The chiseled image has no shell and runs as the non-root user "app" (UID 1654).
WORKDIR /app

FROM runtime AS migrations
COPY --from=bundle /out/efbundle /app/efbundle
ENTRYPOINT ["/app/efbundle"]

FROM runtime AS api
COPY --from=build /out/api /app/
EXPOSE 8080
ENTRYPOINT ["dotnet", "Kitaab.Api.dll"]
