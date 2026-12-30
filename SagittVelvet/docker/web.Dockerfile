# Sagitt.Velvet web: the Flutter app built for the browser, served by nginx.
# Build context is the monorepo root, because the app uses ../sagittarix_core.
FROM ghcr.io/cirruslabs/flutter:3.47.7 AS build
WORKDIR /src
COPY sagittarix_core/ sagittarix_core/
COPY SagittVelvet/ SagittVelvet/
WORKDIR /src/SagittVelvet
RUN flutter pub get && flutter build web --release --dart-define=VELVET_API=/api

FROM nginx:1.29.3-alpine
COPY SagittVelvet/docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /src/SagittVelvet/build/web /usr/share/nginx/html
