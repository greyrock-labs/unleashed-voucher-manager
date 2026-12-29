# syntax=docker/dockerfile:1
# check=skip=InvalidDefaultArgInFrom

# Versions come only from .mise/config.toml, so they cannot drift: CI passes
# them as build arguments, and locally `mise run docker-build` does. There are
# deliberately no defaults; a build without them fails at the first FROM, which
# is why the InvalidDefaultArgInFrom check is skipped above.
ARG RUST_VERSION
ARG NODE_VERSION

# Every stage builds for the target platform, which is the host's unless a build
# asks for another. Releases publish linux/amd64.

# ==============================================================================
# Backend: a static musl binary
# ==============================================================================
FROM rust:${RUST_VERSION}-alpine AS rust-builder

RUN apk add --no-cache musl-dev

WORKDIR /app

# Build the dependencies first so they are cached between source changes.
# The placeholder sources use none of them, so this step alone allows Cargo's
# unused_dependencies lint; the real Cargo.toml is copied back below.
COPY ./backend/Cargo.toml ./backend/Cargo.lock ./
RUN printf '\n[lints.cargo]\nunused_dependencies = "allow"\n' >> Cargo.toml \
  && mkdir src && echo "fn main() {}" > src/main.rs && touch src/lib.rs \
  && cargo build --locked --release \
  && rm -rf src

COPY ./backend/Cargo.toml ./
COPY ./backend/src ./src
RUN touch src/main.rs src/lib.rs \
  && cargo build --locked --release \
  && cp target/release/backend /backend

# ==============================================================================
# Frontend
# ==============================================================================
FROM node:${NODE_VERSION}-alpine AS node-builder

WORKDIR /app

COPY ./frontend/package.json ./frontend/package-lock.json ./
RUN npm ci --no-audit --no-fund

COPY ./frontend ./
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build

# ==============================================================================
# Runtime
# ==============================================================================
FROM node:${NODE_VERSION}-alpine AS runtime

WORKDIR /app

COPY --chmod=755 ./scripts/entrypoint.sh ./scripts/run_wrapper.sh ./
COPY --chmod=755 ./scripts/healthcheck.sh /usr/local/bin/healthcheck.sh

COPY --from=rust-builder --chown=node:node --chmod=755 /backend ./backend

COPY --from=node-builder --chown=node:node /app/public ./frontend/public
COPY --from=node-builder --chown=node:node /app/.next/standalone ./frontend
COPY --from=node-builder --chown=node:node /app/.next/static ./frontend/.next/static

USER node

ENV FRONTEND_BIND_HOST="0.0.0.0"
ENV FRONTEND_BIND_PORT="3000"
ENV FRONTEND_TO_BACKEND_URL="http://127.0.0.1"
ENV BACKEND_BIND_HOST="127.0.0.1"
ENV BACKEND_BIND_PORT="8080"

EXPOSE 3000

HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
  CMD ["/usr/local/bin/healthcheck.sh"]

ENTRYPOINT ["./entrypoint.sh"]
CMD ["./run_wrapper.sh"]
