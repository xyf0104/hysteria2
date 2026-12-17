#!/bin/sh
# Dedicated, fresh Alpine 3.25 x86_64 host only. Never open firewall ports here.
set -eu
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077
cd "$(dirname "$0")"

fail() { printf '%s\n' "$1" >&2; exit 1; }
[ "$(id -u)" = 0 ] && [ "$#" = 1 ] || fail 'Usage: doas sh setup.sh PUBLIC_IPV4'
[ "$(uname -m)" = x86_64 ] && grep -q '^3\.25\.' /etc/alpine-release || fail 'Requires Alpine 3.25 x86_64'
ip -4 route show default | grep -q ' dev eth0\( \|$\)' || fail 'Expected default IPv4 route on eth0'
for path in /etc/hysteria /usr/local/bin/hysteria /var/lib/hy2-quota /etc/init.d/hysteria \
            /etc/init.d/hy2-quota /etc/init.d/hy2-health /usr/local/sbin/hy2-* \
            /etc/sysctl.d/80-hk-hy2.conf /etc/modules-load.d/80-hk-hy2.conf; do
    [ ! -e "$path" ] || fail "Already present: $path. Refusing to overwrite."
done
if id hysteria >/dev/null 2>&1 || apk info -e zram-init >/dev/null 2>&1; then
    fail 'Hysteria user or zram-init already present. Use a fresh image.'
fi
grep -Eq '^https?://.*/community/?$' /etc/apk/repositories || fail 'Enable Alpine v3.25/community first.'
apk add --no-cache ca-certificates curl openssl python3 nftables
python3 -I ./hy2-profile check "$1"
if nft list table inet hy2_budget >/dev/null 2>&1; then fail 'Quota table already exists.'; fi

tmp=$(mktemp -d)
trap 'rm -f "$tmp/hysteria"; rmdir "$tmp"' EXIT
curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 --max-time 180 \
    https://github.com/HyNetworks/hysteria/releases/download/app/v2.14.1/hysteria-linux-amd64 \
    -o "$tmp/hysteria"
printf '%s  %s\n' 365d2ad2c8c3c5318930ed85f9ed2c204154af4159da327d44253f66fc200115 "$tmp/hysteria" | sha256sum -c -

apk add --no-cache zram-init zram-init-openrc
install -m 0644 zram-init /etc/conf.d/zram-init
rc-update add zram-init boot
rc-service zram-init start
if modprobe tcp_bbr && modprobe sch_fq; then
    printf 'tcp_bbr\nsch_fq\n' > /etc/modules-load.d/80-hk-hy2.conf
    install -m 0644 sysctl.conf /etc/sysctl.d/80-hk-hy2.conf
    sysctl -p /etc/sysctl.d/80-hk-hy2.conf
else
    printf '%s\n' 'Kernel TCP BBR/FQ unavailable; keeping the OS defaults.' >&2
fi

addgroup -S hysteria
adduser -S -D -H -s /sbin/nologin -G hysteria hysteria
install -d -m 0755 /usr/local/bin /usr/local/sbin
install -m 0755 "$tmp/hysteria" /usr/local/bin/hysteria
install -d -m 0750 -o root -g hysteria /etc/hysteria
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 730 \
    -subj /CN=hk-hy2.home.arpa -addext subjectAltName=DNS:hk-hy2.home.arpa \
    -keyout /etc/hysteria/server.key -out /etc/hysteria/server.crt
chown root:hysteria /etc/hysteria/server.key /etc/hysteria/server.crt
chmod 0640 /etc/hysteria/server.key /etc/hysteria/server.crt
for f in hy2-profile hy2-quota hy2-health; do
    install -m 0750 "$f" "/usr/local/sbin/$f"
done
hy2-profile init "$1"
for f in hy2-quota hysteria hy2-health; do
    install -m 0755 "init.d/$f" "/etc/init.d/$f"
    rc-update add "$f" default
    rc-service "$f" start
done
hy2-quota status
for n in 1 2 3; do
    sleep 1
    if hy2-health probe; then
        printf '%s\n' 'Local QUIC OK. Keep this client link private:'
        hy2-profile link
        exit 0
    fi
done
fail 'Local QUIC failed. Check rc-service hysteria status and logread.'
