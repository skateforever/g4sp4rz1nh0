# g4sp4rz1nh0 — support/templates
#
# Reference examples of the configuration files g4sp4rz1nh0 renders at
# runtime. They live in /tmp/g4sp4rz1nh0/ (tor/, privoxy/, haproxy/,
# dnsdist.conf, proxychains.conf) and are regenerated on every run from
# conf.d/g4sp4rz1nh0.conf + sources/*.sh.
#
# These .example files are documentation only: edit conf.d/g4sp4rz1nh0.conf
# (or the functions in sources/) — not these files — to change behavior.
# support/ is excluded from the Docker image via .dockerignore.
#
# Files:
#   g4sp4rz1nh0.conf.example        master input config copy (cp to conf.d/g4sp4rz1nh0.conf)
#   torrc.example                   per-instance TOR config (tor/tor<N>/tor_<N>.cfg)
#   haproxy.cfg.example             master HAProxy config (haproxy/g4sp4rz1nh0_tor_master_proxy.cfg)
#   privoxy.conf.example            per-instance Privoxy config (privoxy/privoxy_<N>.cfg)
#   dnsdist.conf.example            dnsdist DNS load balancer (dnsdist.conf)
#   proxychains.conf.example        proxychains-ng config (runtime copy + host ~/.proxychains/proxychains.conf)
#   proxies.txt.example             external proxy candidates (cp manually to support/proxies/proxies.txt)
