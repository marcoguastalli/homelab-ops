# duplicati/

Holds the **exported Duplicati backup-job definition** (JSON, *without*
the passphrase — Duplicati's export offers "as file, without passwords").

Workflow:

1. After the duplicati stack (homelab-services) is deployed and the
   nightly job configured, export it: `backup.kirito.com` → job →
   Export → *as file*, **unencrypted, no passwords**.
2. Commit it here as `backup-job.json` (gitleaks will catch mistakes,
   but check by eye anyway: no passphrase, no tokens).
3. On disaster recovery, import it instead of re-clicking the job
   (RB-004 phase 2 note).

The passphrase itself lives only in `/srv/homelab/secrets/duplicati.env`
and the DR kit
([ADR-012](https://github.com/marcoguastalli/homelab-docs/blob/main/adr/ADR-012-plain-env-secrets.md)).
