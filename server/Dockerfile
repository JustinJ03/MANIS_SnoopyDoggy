# Multi-stage build for the Dart Shelf server.
FROM dart:stable AS build

WORKDIR /app

# Resolve dependencies first for better layer caching.
COPY pubspec.* ./
RUN dart pub get

# Copy source and compile an AOT native executable.
COPY . .
RUN dart compile exe bin/server.dart -o bin/server

# Minimal runtime image with Dart's required shared libraries.
FROM scratch

COPY --from=build /runtime/ /
COPY --from=build /app/bin/server /app/bin/server

ENV HOST=0.0.0.0
ENV PORT=8080

EXPOSE 8080

ENTRYPOINT ["/app/bin/server"]
