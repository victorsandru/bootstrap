#!/usr/bin/env bash
# Day-0 setup for the bootstrap node (Raspberry Pi, Debian 13 trixie, arm64).
# Safe to re-run. Assumes Raspberry Pi Imager already created the user, SSH key and hostname.
#
# The repo isn't on a fresh box yet, so run it from your Mac:
#   ssh bootstrap@192.168.100.200 'sudo bash -s' < bootstrap.sh
set -euo pipefail

USER_NAME=bootstrap
HOST_NAME=pi
DNS_SERVERS="1.1.1.1 1.0.0.1"
SOPS_VERSION=3.13.3
SOPS_SHA256=53b0abacd38ef1b12a66d6c100956691b9cefce018d91f81e73ddf7438b94d77 # sops-v3.13.3.linux.arm64
AGE_VERSION=1.3.2
AGE_SHA256=6b8dc4333c53a5a57c9e5834e3a48f92605d7154014cd07269ff3327db5d37f4  # age-v1.3.2-linux-arm64.tar.gz

log() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "run as root (sudo)"
[[ $(dpkg --print-architecture) == arm64 ]] || die "expected arm64"
id "$USER_NAME" >/dev/null 2>&1 || die "user $USER_NAME missing; set it in Raspberry Pi Imager"
[[ $(hostname) == "$HOST_NAME" ]] || die "hostname is $(hostname), expected $HOST_NAME; set it in Raspberry Pi Imager"

USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

log "hostname resolves locally"
if ! grep -qE "^127\.0\.1\.1\s+$HOST_NAME(\s|$)" /etc/hosts; then
    sed -i '/^127\.0\.1\.1\s/d' /etc/hosts
    echo "127.0.1.1 $HOST_NAME" >> /etc/hosts
fi

# First, because DHCP points the LAN at this box's Pi-hole, which isn't running yet.
log "host DNS -> $DNS_SERVERS"
CONN=$(nmcli -g GENERAL.CONNECTION device show eth0)
[[ -n $CONN ]] || die "no NetworkManager connection on eth0"
if [[ $(nmcli -g ipv4.dns connection show "$CONN") != "${DNS_SERVERS// /,}" ]] \
    || [[ $(nmcli -g ipv4.ignore-auto-dns connection show "$CONN") != yes ]]; then
    nmcli connection modify "$CONN" ipv4.dns "$DNS_SERVERS" ipv4.ignore-auto-dns yes ipv6.ignore-auto-dns yes
    nmcli device reapply eth0
fi

log "apt packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get -y full-upgrade
apt-get -y install ca-certificates curl git jq bind9-dnsutils

log "docker"
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
rm -f /etc/apt/sources.list.d/docker.list # left behind by get.docker.com
cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: arm64
Signed-By: /etc/apt/keyrings/docker.asc
EOF
apt-get update
apt-get -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
usermod -aG docker "$USER_NAME"

log "sops $SOPS_VERSION"
if [[ $(sops --disable-version-check --version 2>/dev/null | awk 'NR==1{print $2}') != "$SOPS_VERSION" ]]; then
    curl -fsSL -o "$TMP/sops" "https://github.com/getsops/sops/releases/download/v$SOPS_VERSION/sops-v$SOPS_VERSION.linux.arm64"
    echo "$SOPS_SHA256  $TMP/sops" | sha256sum -c -
    install -m 0755 "$TMP/sops" /usr/local/bin/sops
fi

log "age $AGE_VERSION"
if [[ $(age --version 2>/dev/null) != "v$AGE_VERSION" ]]; then
    curl -fsSL -o "$TMP/age.tar.gz" "https://github.com/FiloSottile/age/releases/download/v$AGE_VERSION/age-v$AGE_VERSION-linux-arm64.tar.gz"
    echo "$AGE_SHA256  $TMP/age.tar.gz" | sha256sum -c -
    tar -xzf "$TMP/age.tar.gz" -C "$TMP"
    install -m 0755 "$TMP/age/age" "$TMP/age/age-keygen" /usr/local/bin/
fi

log "sudoers"
cat > "$TMP/099_hardening" <<'EOF'
Defaults timestamp_type=tty
Defaults timestamp_timeout=5
EOF
visudo -cf "$TMP/099_hardening"
install -m 0440 -o root -g root "$TMP/099_hardening" /etc/sudoers.d/099_hardening

log "state directories"
S=/var/lib/bootstrap-stack
install -d -m 0755 "$S" "$S/pihole"
install -d -m 0700 "$S/traefik"
install -d -m 0750 -o 1500 -g 1500 "$S/forgejo" "$S/forgejo/data" # forgejo container uid
install -d -m 0700 -o "$USER_NAME" -g "$USER_NAME" "$S/secrets" /var/lib/sops /var/lib/sops/age

log "push-to-deploy repo"
REPO="$USER_HOME/bootstrap"
if [[ ! -d $REPO/.git ]]; then
    sudo -u "$USER_NAME" git init -b main "$REPO"
fi
sudo -u "$USER_NAME" git -C "$REPO" config receive.denyCurrentBranch updateInstead

cat <<EOF

Done. Next steps:
  1. Log out and back in so $USER_NAME picks up the docker group.
  2. From your Mac, restore the age key:
       op read 'op://<vault>/<item>/<field>' | ssh $USER_NAME@192.168.100.200 'umask 077; cat > /var/lib/sops/age/keys.txt'
  3. From your Mac, push the repo:
       git push node main
  4. On the Pi, decrypt secrets and start the stack (see README).
EOF
