FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
WORKDIR /backend
COPY src/ src/
RUN dotnet publish src/Api/Api.csproj -c Release -o /app

FROM mcr.microsoft.com/dotnet/aspnet:10.0
WORKDIR /app
COPY --from=build /app .
USER app
# The host gives the database as separate values and the Firebase service account key as text.
CMD export ConnectionStrings__Default="Host=$DB_HOST;Port=$DB_PORT;Database=$DB_NAME;Username=$DB_USER;Password=$DB_PASSWORD"; \
    if [ -n "$FIREBASE_KEY" ]; then \
      printf %s "$FIREBASE_KEY" > /tmp/firebase.json; \
      export Firebase__CredentialsPath=/tmp/firebase.json; \
    fi; \
    unset FIREBASE_KEY; \
    exec dotnet Api.dll --urls "http://0.0.0.0:${PORT:-8080}"
