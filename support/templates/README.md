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
# Input config templates (copy manually to conf.d/):
#   g4sp4rz1nh0_core.conf.example            colours/dates/user/defaults + runtime root/client path
#   g4sp4rz1nh0_docker.conf.example          docker wrapper settings
#   g4sp4rz1nh0_remote.conf.example          remote fleet + provision settings
#   g4sp4rz1nh0_haproxy.conf.example         master HTTP/SOCKS/stats ports + health checks + header controls
#   g4sp4rz1nh0_privoxy.conf.example         Privoxy instance settings
#   g4sp4rz1nh0_dns.conf.example             dnsdist DNS LB ports/policy
#   g4sp4rz1nh0_tor.conf.example             TOR countries/base/bootstrap/tuning settings
#   g4sp4rz1nh0_external_proxies.conf.example  external proxy pool + validation
#
# Other example files (documentation / runtime data):
#   torrc.example                   per-instance TOR config (generated)
#   haproxy.cfg.example             master HAProxy config (generated)
#   privoxy.conf.example            per-instance Privoxy config (generated)
#   dnsdist.conf.example            dnsdist DNS load balancer (generated)
#   proxychains.conf.example        proxychains-ng config (generated)
#   proxies.txt.example             external proxy candidates (cp manually to support/proxies/proxies.txt)
