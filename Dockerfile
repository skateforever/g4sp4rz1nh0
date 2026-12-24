FROM debian:bookworm-slim

# g4sp4rz1nh0 — TOR proxy mesh (HAProxy master + Privoxy per TOR instance).
# The VPN stays on the HOST: containers egress through the host default route,
# so no VPN/NET_ADMIN/tun device is needed here.
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      coreutils \
      curl \
      dnsdist \
      expect \
      haproxy \
      iproute2 \
      privoxy \
      procps \
      proxychains4 \
      tor \
      tor-geoipdb \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /opt/g4sp4rz1nh0

COPY g4sp4rz1nh0 /opt/g4sp4rz1nh0/g4sp4rz1nh0
COPY conf.d/ /opt/g4sp4rz1nh0/conf.d/
COPY functions/ /opt/g4sp4rz1nh0/functions/
COPY sources/ /opt/g4sp4rz1nh0/sources/

RUN chmod +x /opt/g4sp4rz1nh0/g4sp4rz1nh0 \
 && useradd --create-home --uid 1000 --shell /usr/sbin/nologin g4sp4rz1nh0
USER g4sp4rz1nh0

# bash prefix: g4sp4rz1nh0-docker bind-mounts the repo over /opt/g4sp4rz1nh0
# (read-only) so conf.d/functions/sources changes don't need a rebuild, and
# bind-mounted files may not keep the exec bit.
ENTRYPOINT ["/bin/bash", "/opt/g4sp4rz1nh0/g4sp4rz1nh0"]
CMD []
