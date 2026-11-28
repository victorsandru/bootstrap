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
sops -d --extract '["pihole_password"]'    secrets.enc.yaml > $S/pihole_password
sops -d --extract '["forgejo_secret_key"]' secrets.enc.yaml > $S/forgejo_secret_key
chmod 0444 $S/*
docker compose up -d --force-recreate pihole forgejo
```

`chmod 0444` lets forgejo (uid 1500) read its secret inside the container; the `0700` directory keeps other host users out.
