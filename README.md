## Seeding the bootstrap node

The bootstrap node needs to be seeded with day 0 services. Such as DNS, Forgejo, and ArgoCD bootstrap.

### Pushing a change to the bootstrap host
Deploy to the host by pushing to deploy. Push your changes to main, and with an SSH-able machine, run:

```bash
git remote add node ssh://bootstrap@192.168.100.200/~/bootstrap
git push node main
```

The bootstrap host is configured for it's Git to accept the push over ssh and update the files on disk. `git config receive.denyCurrentBranch updateInstead`

### Runbooks

#### Secrets Management with SOPS

WSL:
    `SOPS_AGE_KEY="$(op.exe read 'op://<vault>/<key>/<field>')" sops edit secrets.enc.yaml`
Mac:
    `SOPS_AGE_KEY="$(op read 'op://<vault>/<key>/<field>')" sops edit secrets.enc.yaml`

To load the key automatically (needed for `tofu`), add to `~/.bashrc`. SOPS runs this command whenever it needs to decrypt, so the key never touches disk:
```bash
export SOPS_AGE_KEY_CMD="op.exe read op://Atlas/AgePersonal/private"   # WSL
export SOPS_AGE_KEY_CMD="op read op://Atlas/AgePersonal/private"       # Mac
```
Don't add quotes around the `op://` path; SOPS may not run the command through a shell, so the quotes would be passed through literally.

#### Talos machine configs

Only `talos/talsecret.sops.yaml` (the `talosctl gen secrets` bundle) is encrypted. Configs are rendered from stock `talosctl gen config` plus plaintext patches: `talos/<role>/` then `talos/node/<host>/`. Nodes, IPs and versions live in `talos/cluster.yaml`.

Tools and tasks are pinned in `.mise.toml` and `mise-tasks/` (`mise install`, then `mise tasks` to list). Needs `SOPS_AGE_KEY_CMD` set (see above).
```bash
mise run talos:nodes                        # list nodes
mise run talos:render-config w-op5080       # print the full config (contains secrets)
mise run talos:diff                         # dry-run against every node
mise run talos:apply-node w-op5080 -- --mode=no-reboot
```

#### Bootstrapping the cluster (Cilium, Argo CD)

Talos runs without a CNI, so nothing schedules until Cilium is up. Apply in order:
```bash
(cd cilium && tofu init && tofu apply)   # CNI, nodes go Ready
(cd argocd && tofu init && tofu apply)   # Argo CD, repo secret, root app
```
The Cilium and Argo CD releases are install-once (`ignore_changes = all`, `prevent_destroy`): after the first apply Argo manages them, so later applies leave them alone. Keep `cilium/values.yaml` networking settings in line with the Cilium app in the infra repo.

#### Deploying secrets to the host

Secrets are encrypted in `secrets.enc.yaml` and decrypted by hand on the Pi into
`/var/lib/bootstrap-stack/secrets/`. Run this after a secret changes.
Every key in `secrets.enc.yaml` needs a line here.

One-time setup:
```bash
sudo install -d -o bootstrap -g bootstrap -m 0700 /var/lib/bootstrap-stack/secrets
sudo chown -R bootstrap:bootstrap /var/lib/sops && sudo chmod 0600 /var/lib/sops/age/keys.txt
```

Decrypt (on the Pi, after `git push node main`):
```bash
cd ~/bootstrap
export SOPS_AGE_KEY_FILE=/var/lib/sops/age/keys.txt
S=/var/lib/bootstrap-stack/secrets
sops -d --extract '["pihole_password"]'        secrets.enc.yaml > $S/pihole_password
sops -d --extract '["forgejo_secret_key"]'     secrets.enc.yaml > $S/forgejo_secret_key
sops -d --extract '["cloudflare_api_token"]'   secrets.enc.yaml > $S/cloudflare_api_token
sops -d --extract '["traefik_dashboard_auth"]' secrets.enc.yaml > $S/traefik_dashboard_auth
chmod 0444 $S/*
docker compose up -d --force-recreate pihole forgejo traefik
```

`cloudflare_api_token` is a Cloudflare API token scoped to **Zone → DNS → Edit** on `vslab.ca` only; traefik uses it for DNS-01 challenges.

`traefik_dashboard_auth` is the basic-auth line for the Traefik dashboard, generated with `htpasswd -nB admin` (bcrypt). Don't double the `$` signs; compose never parses this file.

`chmod 0444` lets forgejo (uid 1500) read its secret inside the container; the `0700` directory keeps other host users out.
