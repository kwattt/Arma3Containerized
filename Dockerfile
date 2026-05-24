FROM debian:trixie-slim

LABEL maintainer="ARMA 3 Server"
LABEL org.opencontainers.image.description="ARMA 3 Dedicated Server Container Image using SteamCMD"

# Install dependencies in a single layer with cleanup
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        lib32stdc++6 \
        lib32gcc-s1 \
        libcurl4 \
        libssl3 \
        ca-certificates \
        wget \
        curl \
        libstdc++6 \
        libc6 \
        procps \
        gosu \
    # Install SteamCMD
    && mkdir -p /steamcmd \
    && cd /steamcmd \
    && curl -sqL "https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz" | tar zxf - \
    && chmod +x /steamcmd/steamcmd.sh \
    # Create arma user
    && groupadd -g 1000 arma \
    && useradd -u 1000 -g arma -d /arma3 -m -s /bin/bash arma \
    # Create directories
    && mkdir -p /arma3/server /arma3/configs /arma3/mods /arma3/servermods /arma3/steamapps \
    && chown -R arma:arma /arma3 /steamcmd \
    # Cleanup
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Copy entrypoint and scripts
COPY --chown=arma:arma entrypoint.sh /entrypoint.sh
COPY --chown=arma:arma scripts/ /scripts/
RUN chmod +x /entrypoint.sh /scripts/*.sh

# UID is set at runtime via docker compose `user:` — matches host for bind mounts
# Environment variables with sensible defaults
ENV STEAM_USER=""
ENV STEAM_PASSWORD=""
ENV STEAM_BRANCH="public"
ENV STEAM_BRANCH_PASSWORD=""
ENV STEAM_VALIDATE=""

ENV ARMA_BINARY="./arma3server_x64"
ENV ARMA_CONFIG="main.cfg"
ENV ARMA_PROFILE="server"
ENV ARMA_WORLD="empty"
ENV ARMA_LIMITFPS=1000
ENV ARMA_PARAMS=""
ENV ARMA_CDLC=""

ENV HEADLESS_CLIENTS=0
ENV HEADLESS_CLIENTS_PROFILE="\$profile-hc-\$i"

ENV PORT=2302

ENV MODS_LOCAL="true"
ENV MODS_PRESET=""
ENV MODS_WORKSHOP_IDS=""
ENV CLEAR_KEYS="true"
ENV SKIP_INSTALL="false"

# Arma 3 ports + Steam query + optional headless
EXPOSE 2302/udp
EXPOSE 2303/udp
EXPOSE 2304/udp
EXPOSE 2305/udp
EXPOSE 2306/udp
EXPOSE 2302/tcp
EXPOSE 8766/udp
EXPOSE 27016/udp

WORKDIR /arma3
STOPSIGNAL SIGINT

ENTRYPOINT ["/entrypoint.sh"]
