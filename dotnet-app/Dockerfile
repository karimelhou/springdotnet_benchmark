FROM mcr.microsoft.com/dotnet/aspnet:8.0 AS base
WORKDIR /app
EXPOSE 8080

FROM mcr.microsoft.com/dotnet/sdk:8.0 AS build
WORKDIR /src
COPY ["dotnet-app.csproj", "."]
RUN dotnet restore "dotnet-app.csproj"
COPY . .
RUN dotnet build "dotnet-app.csproj" -c Release -o /app/build

FROM build AS publish
RUN dotnet publish "dotnet-app.csproj" -c Release -o /app/publish

FROM base AS final
WORKDIR /app
COPY --from=publish /app/publish .
ENV ASPNETCORE_URLS=http://+:8080
ENTRYPOINT ["dotnet", "dotnet-app.dll"]