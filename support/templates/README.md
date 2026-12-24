# g4sp4rz1nh0 — support/templates
#
# Reference examples of the configuration files g4sp4rz1nh0 renders at
# runtime. They live in /tmp/g4sp4rz1nh0/ (tor/, privoxy/, haproxy/,
# dnsdist.conf, proxychains.conf) and are regenerated on every run from
# conf.d/g4sp4rz1nh0_*.conf + sources/*.sh.
#
# These .example files are documentation only: edit the matching file in
# conf.d/ (or the functions in sources/) — not these files — to change behavior.
# Copy the split configs manually into conf.d/ (preflight prints the cp lines):
#   cp support/templates/g4sp4rz1nh0_core.conf.example conf.d/g4sp4rz1nh0_core.conf
#   ... one per g4sp4rz1nh0_*.conf file ...
# support/ is excluded from the Docker image via .dockerignore.
#
# Files:
#   g4sp4rz1nh0_core.conf.example            colours/dates/user/defaults + runtime paths
#   g4sp4rz1nh0_docker.conf.example          docker wrapper settings
#   g4sp4rz1nh0_remote.conf.example          remote fleet settings
#   g4sp4rz1nh0_provision.conf.example       terraform + ansible provisioning settings
#   g4sp4rz1nh0_countries.conf.example       TOR country lists + rotation timing
#   g4sp4rz1nh0_haproxy.conf.example         master HTTP/SOCKS/stats ports + health checks
#   g4sp4rz1nh0_privoxy.conf.example         Privoxy instance settings
#   g4sp4rz1nh0_dns.conf.example             dnsdist DNS LB ports/policy
#   g4sp4rz1nh0_client.conf.example          proxychains client helper path
#   g4sp4rz1nh0_tor.conf.example             TOR base ports/bootstrap/leak protection
#   g4sp4rz1nh0_external_proxies.conf.example  external proxy pool + validation
#   g4sp4rz1nh0_tor_tuning.conf.example      torrc tuning directives (OPSEC + SPEED)
#   torrc.example                   per-instance TOR config (tor/tor<N>/tor_<N>.cfg)
#   haproxy.cfg.example             master HAProxy config (haproxy/g4sp4rz1nh0_tor_master_proxy.cfg)
#   privoxy.conf.example            per-instance Privoxy config (privoxy/privoxy_<N>.cfg)
#   dnsdist.conf.example            dnsdist DNS load balancer (dnsdist.conf)
#   proxychains.conf.example        proxychains-ng config (runtime copy + host ~/.proxychains/proxychains.conf)
#   proxies.txt.example             external proxy candidates (cp manually to support/proxies/proxies.txt)
