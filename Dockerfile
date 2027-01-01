# 1. Aplikasi web (Flutter) untuk pengelola
FROM ghcr.io/cirruslabs/flutter:3.41.9 AS web
WORKDIR /src/mobile
COPY mobile/ ./
RUN python3 tool/prepare_platforms.py && flutter pub get && flutter build web --release --no-web-resources-cdn

# 2. Backend (NestJS)
FROM node:22-bookworm-slim AS build
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends openssl ca-certificates && rm -rf /var/lib/apt/lists/*
COPY backend/package*.json ./
RUN npm ci
COPY backend/ ./
RUN npm run build && npm prune --omit=dev

# 3. Hasil akhir, dijalankan tanpa hak root
FROM node:22-bookworm-slim
WORKDIR /app
ENV NODE_ENV=production
RUN apt-get update && apt-get install -y --no-install-recommends openssl ca-certificates && rm -rf /var/lib/apt/lists/*
COPY --from=build --chown=node:node /app ./
COPY --from=web --chown=node:node /src/mobile/build/web ./public
USER node
EXPOSE 3000
CMD ["sh", "-c", "npx prisma migrate deploy && node dist/seed.js && exec node dist/main.js"]
