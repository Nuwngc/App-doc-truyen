# --- Stage 1: Build Rust binary ---
FROM rust:1.82-slim-bookworm AS builder

WORKDIR /usr/src/app
COPY Cargo.toml ./
RUN mkdir src && echo "fn main() {}" > src/main.rs && cargo build --release && rm -rf src

COPY src ./src
RUN touch src/main.rs && cargo build --release

# --- Stage 2: Runtime image với ffmpeg & edge-tts ---
FROM debian:bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    ffmpeg \
    python3 \
    python3-pip \
    && pip3 install --no-cache-dir --break-system-packages edge-tts \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
RUN mkdir -p /app/audio_cache/chapters /app/audio_cache/merged

COPY --from=builder /usr/src/app/target/release/tu-tien-tts-server /app/tts-server

ENV PORT=8000
ENV AUDIO_CACHE_DIR=/app/audio_cache
ENV TTS_VOICE=vi-VN-HoaiMyNeural

EXPOSE 8000
CMD ["/app/tts-server"]
